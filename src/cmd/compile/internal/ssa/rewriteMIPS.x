// Code generated from _gen/MIPS.rules using 'go generate'; DO NOT EDIT.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/rewriteMIPS.go
module ssa

import cmd.compile.internal.types
import unsafe as _

//go:linkname rewrite_value_mips cmd/compile/internal/ssa.rewriteValueMIPS
function rewrite_value_mips(mutable v: &Value) -> boolean {
    when v.op is {
        OP_ABS => {
            v.op = OP_MIPSABSD
            return true
        }
        OP_ADD16 => {
            v.op = OP_MIPSADD
            return true
        }
        OP_ADD32 => {
            v.op = OP_MIPSADD
            return true
        }
        OP_ADD32_F => {
            v.op = OP_MIPSADDF
            return true
        }
        OP_ADD32WITHCARRY => {
            return rewrite_value_mips_op_add32withcarry(v)
        }
        OP_ADD64_F => {
            v.op = OP_MIPSADDD
            return true
        }
        OP_ADD8 => {
            v.op = OP_MIPSADD
            return true
        }
        OP_ADD_PTR => {
            v.op = OP_MIPSADD
            return true
        }
        OP_ADDR => {
            return rewrite_value_mips_op_addr(v)
        }
        OP_AND16 => {
            v.op = OP_MIPSAND
            return true
        }
        OP_AND32 => {
            v.op = OP_MIPSAND
            return true
        }
        OP_AND8 => {
            v.op = OP_MIPSAND
            return true
        }
        OP_AND_B => {
            v.op = OP_MIPSAND
            return true
        }
        OP_ATOMIC_ADD32 => {
            v.op = OP_MIPS_LOWERED_ATOMIC_ADD
            return true
        }
        OP_ATOMIC_AND32 => {
            v.op = OP_MIPS_LOWERED_ATOMIC_AND
            return true
        }
        OP_ATOMIC_AND8 => {
            return rewrite_value_mips_op_atomic_and8(v)
        }
        OP_ATOMIC_COMPARE_AND_SWAP32 => {
            v.op = OP_MIPS_LOWERED_ATOMIC_CAS
            return true
        }
        OP_ATOMIC_EXCHANGE32 => {
            v.op = OP_MIPS_LOWERED_ATOMIC_EXCHANGE
            return true
        }
        OP_ATOMIC_LOAD32 => {
            v.op = OP_MIPS_LOWERED_ATOMIC_LOAD32
            return true
        }
        OP_ATOMIC_LOAD8 => {
            v.op = OP_MIPS_LOWERED_ATOMIC_LOAD8
            return true
        }
        OP_ATOMIC_LOAD_PTR => {
            v.op = OP_MIPS_LOWERED_ATOMIC_LOAD32
            return true
        }
        OP_ATOMIC_OR32 => {
            v.op = OP_MIPS_LOWERED_ATOMIC_OR
            return true
        }
        OP_ATOMIC_OR8 => {
            return rewrite_value_mips_op_atomic_or8(v)
        }
        OP_ATOMIC_STORE32 => {
            v.op = OP_MIPS_LOWERED_ATOMIC_STORE32
            return true
        }
        OP_ATOMIC_STORE8 => {
            v.op = OP_MIPS_LOWERED_ATOMIC_STORE8
            return true
        }
        OP_ATOMIC_STORE_PTR_NO_WB => {
            v.op = OP_MIPS_LOWERED_ATOMIC_STORE32
            return true
        }
        OP_AVG32U => {
            return rewrite_value_mips_op_avg32u(v)
        }
        OP_BIT_LEN16 => {
            return rewrite_value_mips_op_bit_len16(v)
        }
        OP_BIT_LEN32 => {
            return rewrite_value_mips_op_bit_len32(v)
        }
        OP_BIT_LEN8 => {
            return rewrite_value_mips_op_bit_len8(v)
        }
        OP_CLOSURE_CALL => {
            v.op = OP_MIPSCAL_LCLOSURE
            return true
        }
        OP_COM16 => {
            return rewrite_value_mips_op_com16(v)
        }
        OP_COM32 => {
            return rewrite_value_mips_op_com32(v)
        }
        OP_COM8 => {
            return rewrite_value_mips_op_com8(v)
        }
        OP_CONST16 => {
            return rewrite_value_mips_op_const16(v)
        }
        OP_CONST32 => {
            return rewrite_value_mips_op_const32(v)
        }
        OP_CONST32_F => {
            v.op = OP_MIPSMOV_FCONST
            return true
        }
        OP_CONST64_F => {
            v.op = OP_MIPSMOV_DCONST
            return true
        }
        OP_CONST8 => {
            return rewrite_value_mips_op_const8(v)
        }
        OP_CONST_BOOL => {
            return rewrite_value_mips_op_const_bool(v)
        }
        OP_CONST_NIL => {
            return rewrite_value_mips_op_const_nil(v)
        }
        OP_CTZ16 => {
            return rewrite_value_mips_op_ctz16(v)
        }
        OP_CTZ16_NON_ZERO => {
            v.op = OP_CTZ32
            return true
        }
        OP_CTZ32 => {
            return rewrite_value_mips_op_ctz32(v)
        }
        OP_CTZ32_NON_ZERO => {
            v.op = OP_CTZ32
            return true
        }
        OP_CTZ8 => {
            return rewrite_value_mips_op_ctz8(v)
        }
        OP_CTZ8_NON_ZERO => {
            v.op = OP_CTZ32
            return true
        }
        OP_CVT32_FTO32 => {
            v.op = OP_MIPSTRUNCFW
            return true
        }
        OP_CVT32_FTO64_F => {
            v.op = OP_MIPSMOVFD
            return true
        }
        OP_CVT32TO32_F => {
            v.op = OP_MIPSMOVWF
            return true
        }
        OP_CVT32TO64_F => {
            v.op = OP_MIPSMOVWD
            return true
        }
        OP_CVT64_FTO32 => {
            v.op = OP_MIPSTRUNCDW
            return true
        }
        OP_CVT64_FTO32_F => {
            v.op = OP_MIPSMOVDF
            return true
        }
        OP_CVT_BOOL_TO_UINT8 => {
            v.op = OP_COPY
            return true
        }
        OP_DIV16 => {
            return rewrite_value_mips_op_div16(v)
        }
        OP_DIV16U => {
            return rewrite_value_mips_op_div16u(v)
        }
        OP_DIV32 => {
            return rewrite_value_mips_op_div32(v)
        }
        OP_DIV32_F => {
            v.op = OP_MIPSDIVF
            return true
        }
        OP_DIV32U => {
            return rewrite_value_mips_op_div32u(v)
        }
        OP_DIV64_F => {
            v.op = OP_MIPSDIVD
            return true
        }
        OP_DIV8 => {
            return rewrite_value_mips_op_div8(v)
        }
        OP_DIV8U => {
            return rewrite_value_mips_op_div8u(v)
        }
        OP_EQ16 => {
            return rewrite_value_mips_op_eq16(v)
        }
        OP_EQ32 => {
            return rewrite_value_mips_op_eq32(v)
        }
        OP_EQ32_F => {
            return rewrite_value_mips_op_eq32_f(v)
        }
        OP_EQ64_F => {
            return rewrite_value_mips_op_eq64_f(v)
        }
        OP_EQ8 => {
            return rewrite_value_mips_op_eq8(v)
        }
        OP_EQ_B => {
            return rewrite_value_mips_op_eq_b(v)
        }
        OP_EQ_PTR => {
            return rewrite_value_mips_op_eq_ptr(v)
        }
        OP_GET_CALLER_PC => {
            v.op = OP_MIPS_LOWERED_GET_CALLER_PC
            return true
        }
        OP_GET_CALLER_SP => {
            v.op = OP_MIPS_LOWERED_GET_CALLER_SP
            return true
        }
        OP_GET_CLOSURE_PTR => {
            v.op = OP_MIPS_LOWERED_GET_CLOSURE_PTR
            return true
        }
        OP_HMUL32 => {
            return rewrite_value_mips_op_hmul32(v)
        }
        OP_HMUL32U => {
            return rewrite_value_mips_op_hmul32u(v)
        }
        OP_INTER_CALL => {
            v.op = OP_MIPSCAL_LINTER
            return true
        }
        OP_IS_IN_BOUNDS => {
            return rewrite_value_mips_op_is_in_bounds(v)
        }
        OP_IS_NON_NIL => {
            return rewrite_value_mips_op_is_non_nil(v)
        }
        OP_IS_SLICE_IN_BOUNDS => {
            return rewrite_value_mips_op_is_slice_in_bounds(v)
        }
        OP_LEQ16 => {
            return rewrite_value_mips_op_leq16(v)
        }
        OP_LEQ16_U => {
            return rewrite_value_mips_op_leq16_u(v)
        }
        OP_LEQ32 => {
            return rewrite_value_mips_op_leq32(v)
        }
        OP_LEQ32_F => {
            return rewrite_value_mips_op_leq32_f(v)
        }
        OP_LEQ32_U => {
            return rewrite_value_mips_op_leq32_u(v)
        }
        OP_LEQ64_F => {
            return rewrite_value_mips_op_leq64_f(v)
        }
        OP_LEQ8 => {
            return rewrite_value_mips_op_leq8(v)
        }
        OP_LEQ8_U => {
            return rewrite_value_mips_op_leq8_u(v)
        }
        OP_LESS16 => {
            return rewrite_value_mips_op_less16(v)
        }
        OP_LESS16_U => {
            return rewrite_value_mips_op_less16_u(v)
        }
        OP_LESS32 => {
            return rewrite_value_mips_op_less32(v)
        }
        OP_LESS32_F => {
            return rewrite_value_mips_op_less32_f(v)
        }
        OP_LESS32_U => {
            return rewrite_value_mips_op_less32_u(v)
        }
        OP_LESS64_F => {
            return rewrite_value_mips_op_less64_f(v)
        }
        OP_LESS8 => {
            return rewrite_value_mips_op_less8(v)
        }
        OP_LESS8_U => {
            return rewrite_value_mips_op_less8_u(v)
        }
        OP_LOAD => {
            return rewrite_value_mips_op_load(v)
        }
        OP_LOCAL_ADDR => {
            return rewrite_value_mips_op_local_addr(v)
        }
        OP_LSH16X16 => {
            return rewrite_value_mips_op_lsh16x16(v)
        }
        OP_LSH16X32 => {
            return rewrite_value_mips_op_lsh16x32(v)
        }
        OP_LSH16X64 => {
            return rewrite_value_mips_op_lsh16x64(v)
        }
        OP_LSH16X8 => {
            return rewrite_value_mips_op_lsh16x8(v)
        }
        OP_LSH32X16 => {
            return rewrite_value_mips_op_lsh32x16(v)
        }
        OP_LSH32X32 => {
            return rewrite_value_mips_op_lsh32x32(v)
        }
        OP_LSH32X64 => {
            return rewrite_value_mips_op_lsh32x64(v)
        }
        OP_LSH32X8 => {
            return rewrite_value_mips_op_lsh32x8(v)
        }
        OP_LSH8X16 => {
            return rewrite_value_mips_op_lsh8x16(v)
        }
        OP_LSH8X32 => {
            return rewrite_value_mips_op_lsh8x32(v)
        }
        OP_LSH8X64 => {
            return rewrite_value_mips_op_lsh8x64(v)
        }
        OP_LSH8X8 => {
            return rewrite_value_mips_op_lsh8x8(v)
        }
        OP_MIPSADD => {
            return rewrite_value_mips_op_mipsadd(v)
        }
        OP_MIPSAD_DCONST => {
            return rewrite_value_mips_op_mipsad_dconst(v)
        }
        OP_MIPSAND => {
            return rewrite_value_mips_op_mipsand(v)
        }
        OP_MIPSAN_DCONST => {
            return rewrite_value_mips_op_mipsan_dconst(v)
        }
        OP_MIPSCMOVZ => {
            return rewrite_value_mips_op_mipscmovz(v)
        }
        OP_MIPSCMOV_ZZERO => {
            return rewrite_value_mips_op_mipscmov_zzero(v)
        }
        OP_MIPS_LOWERED_ATOMIC_ADD => {
            return rewrite_value_mips_op_mips_lowered_atomic_add(v)
        }
        OP_MIPS_LOWERED_ATOMIC_STORE32 => {
            return rewrite_value_mips_op_mips_lowered_atomic_store32(v)
        }
        OP_MIPS_LOWERED_PANIC_BOUNDS_RC => {
            return rewrite_value_mips_op_mips_lowered_panic_bounds_rc(v)
        }
        OP_MIPS_LOWERED_PANIC_BOUNDS_RR => {
            return rewrite_value_mips_op_mips_lowered_panic_bounds_rr(v)
        }
        OP_MIPS_LOWERED_PANIC_EXTEND_RC => {
            return rewrite_value_mips_op_mips_lowered_panic_extend_rc(v)
        }
        OP_MIPS_LOWERED_PANIC_EXTEND_RR => {
            return rewrite_value_mips_op_mips_lowered_panic_extend_rr(v)
        }
        OP_MIPSMOVB_ULOAD => {
            return rewrite_value_mips_op_mipsmovb_uload(v)
        }
        OP_MIPSMOVB_UREG => {
            return rewrite_value_mips_op_mipsmovb_ureg(v)
        }
        OP_MIPSMOV_BLOAD => {
            return rewrite_value_mips_op_mipsmov_bload(v)
        }
        OP_MIPSMOV_BREG => {
            return rewrite_value_mips_op_mipsmov_breg(v)
        }
        OP_MIPSMOV_BSTORE => {
            return rewrite_value_mips_op_mipsmov_bstore(v)
        }
        OP_MIPSMOV_BSTOREZERO => {
            return rewrite_value_mips_op_mipsmov_bstorezero(v)
        }
        OP_MIPSMOV_DLOAD => {
            return rewrite_value_mips_op_mipsmov_dload(v)
        }
        OP_MIPSMOV_DSTORE => {
            return rewrite_value_mips_op_mipsmov_dstore(v)
        }
        OP_MIPSMOV_FLOAD => {
            return rewrite_value_mips_op_mipsmov_fload(v)
        }
        OP_MIPSMOV_FSTORE => {
            return rewrite_value_mips_op_mipsmov_fstore(v)
        }
        OP_MIPSMOVH_ULOAD => {
            return rewrite_value_mips_op_mipsmovh_uload(v)
        }
        OP_MIPSMOVH_UREG => {
            return rewrite_value_mips_op_mipsmovh_ureg(v)
        }
        OP_MIPSMOV_HLOAD => {
            return rewrite_value_mips_op_mipsmov_hload(v)
        }
        OP_MIPSMOV_HREG => {
            return rewrite_value_mips_op_mipsmov_hreg(v)
        }
        OP_MIPSMOV_HSTORE => {
            return rewrite_value_mips_op_mipsmov_hstore(v)
        }
        OP_MIPSMOV_HSTOREZERO => {
            return rewrite_value_mips_op_mipsmov_hstorezero(v)
        }
        OP_MIPSMOV_WLOAD => {
            return rewrite_value_mips_op_mipsmov_wload(v)
        }
        OP_MIPSMOV_WNOP => {
            return rewrite_value_mips_op_mipsmov_wnop(v)
        }
        OP_MIPSMOV_WREG => {
            return rewrite_value_mips_op_mipsmov_wreg(v)
        }
        OP_MIPSMOV_WSTORE => {
            return rewrite_value_mips_op_mipsmov_wstore(v)
        }
        OP_MIPSMOV_WSTOREZERO => {
            return rewrite_value_mips_op_mipsmov_wstorezero(v)
        }
        OP_MIPSMUL => {
            return rewrite_value_mips_op_mipsmul(v)
        }
        OP_MIPSNEG => {
            return rewrite_value_mips_op_mipsneg(v)
        }
        OP_MIPSOR => {
            return rewrite_value_mips_op_mipsor(v)
        }
        OP_MIPSO_RCONST => {
            return rewrite_value_mips_op_mipso_rconst(v)
        }
        OP_MIPSSGT => {
            return rewrite_value_mips_op_mipssgt(v)
        }
        OP_MIPSSGTU => {
            return rewrite_value_mips_op_mipssgtu(v)
        }
        OP_MIPSSGT_UCONST => {
            return rewrite_value_mips_op_mipssgt_uconst(v)
        }
        OP_MIPSSGT_UZERO => {
            return rewrite_value_mips_op_mipssgt_uzero(v)
        }
        OP_MIPSSG_TCONST => {
            return rewrite_value_mips_op_mipssg_tconst(v)
        }
        OP_MIPSSG_TZERO => {
            return rewrite_value_mips_op_mipssg_tzero(v)
        }
        OP_MIPSSLL => {
            return rewrite_value_mips_op_mipssll(v)
        }
        OP_MIPSSL_LCONST => {
            return rewrite_value_mips_op_mipssl_lconst(v)
        }
        OP_MIPSSRA => {
            return rewrite_value_mips_op_mipssra(v)
        }
        OP_MIPSSR_ACONST => {
            return rewrite_value_mips_op_mipssr_aconst(v)
        }
        OP_MIPSSRL => {
            return rewrite_value_mips_op_mipssrl(v)
        }
        OP_MIPSSR_LCONST => {
            return rewrite_value_mips_op_mipssr_lconst(v)
        }
        OP_MIPSSUB => {
            return rewrite_value_mips_op_mipssub(v)
        }
        OP_MIPSSU_BCONST => {
            return rewrite_value_mips_op_mipssu_bconst(v)
        }
        OP_MIPSXOR => {
            return rewrite_value_mips_op_mipsxor(v)
        }
        OP_MIPSXO_RCONST => {
            return rewrite_value_mips_op_mipsxo_rconst(v)
        }
        OP_MOD16 => {
            return rewrite_value_mips_op_mod16(v)
        }
        OP_MOD16U => {
            return rewrite_value_mips_op_mod16u(v)
        }
        OP_MOD32 => {
            return rewrite_value_mips_op_mod32(v)
        }
        OP_MOD32U => {
            return rewrite_value_mips_op_mod32u(v)
        }
        OP_MOD8 => {
            return rewrite_value_mips_op_mod8(v)
        }
        OP_MOD8U => {
            return rewrite_value_mips_op_mod8u(v)
        }
        OP_MOVE => {
            return rewrite_value_mips_op_move(v)
        }
        OP_MUL16 => {
            v.op = OP_MIPSMUL
            return true
        }
        OP_MUL32 => {
            v.op = OP_MIPSMUL
            return true
        }
        OP_MUL32_F => {
            v.op = OP_MIPSMULF
            return true
        }
        OP_MUL32UHILO => {
            v.op = OP_MIPSMULTU
            return true
        }
        OP_MUL64_F => {
            v.op = OP_MIPSMULD
            return true
        }
        OP_MUL8 => {
            v.op = OP_MIPSMUL
            return true
        }
        OP_NEG16 => {
            v.op = OP_MIPSNEG
            return true
        }
        OP_NEG32 => {
            v.op = OP_MIPSNEG
            return true
        }
        OP_NEG32_F => {
            v.op = OP_MIPSNEGF
            return true
        }
        OP_NEG64_F => {
            v.op = OP_MIPSNEGD
            return true
        }
        OP_NEG8 => {
            v.op = OP_MIPSNEG
            return true
        }
        OP_NEQ16 => {
            return rewrite_value_mips_op_neq16(v)
        }
        OP_NEQ32 => {
            return rewrite_value_mips_op_neq32(v)
        }
        OP_NEQ32_F => {
            return rewrite_value_mips_op_neq32_f(v)
        }
        OP_NEQ64_F => {
            return rewrite_value_mips_op_neq64_f(v)
        }
        OP_NEQ8 => {
            return rewrite_value_mips_op_neq8(v)
        }
        OP_NEQ_B => {
            v.op = OP_MIPSXOR
            return true
        }
        OP_NEQ_PTR => {
            return rewrite_value_mips_op_neq_ptr(v)
        }
        OP_NIL_CHECK => {
            v.op = OP_MIPS_LOWERED_NIL_CHECK
            return true
        }
        OP_NOT => {
            return rewrite_value_mips_op_not(v)
        }
        OP_OFF_PTR => {
            return rewrite_value_mips_op_off_ptr(v)
        }
        OP_OR16 => {
            v.op = OP_MIPSOR
            return true
        }
        OP_OR32 => {
            v.op = OP_MIPSOR
            return true
        }
        OP_OR8 => {
            v.op = OP_MIPSOR
            return true
        }
        OP_OR_B => {
            v.op = OP_MIPSOR
            return true
        }
        OP_PANIC_BOUNDS => {
            v.op = OP_MIPS_LOWERED_PANIC_BOUNDS_RR
            return true
        }
        OP_PANIC_EXTEND => {
            v.op = OP_MIPS_LOWERED_PANIC_EXTEND_RR
            return true
        }
        OP_PUB_BARRIER => {
            v.op = OP_MIPS_LOWERED_PUB_BARRIER
            return true
        }
        OP_ROTATE_LEFT16 => {
            return rewrite_value_mips_op_rotate_left16(v)
        }
        OP_ROTATE_LEFT32 => {
            return rewrite_value_mips_op_rotate_left32(v)
        }
        OP_ROTATE_LEFT64 => {
            return rewrite_value_mips_op_rotate_left64(v)
        }
        OP_ROTATE_LEFT8 => {
            return rewrite_value_mips_op_rotate_left8(v)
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
            return rewrite_value_mips_op_rsh16_ux16(v)
        }
        OP_RSH16_UX32 => {
            return rewrite_value_mips_op_rsh16_ux32(v)
        }
        OP_RSH16_UX64 => {
            return rewrite_value_mips_op_rsh16_ux64(v)
        }
        OP_RSH16_UX8 => {
            return rewrite_value_mips_op_rsh16_ux8(v)
        }
        OP_RSH16X16 => {
            return rewrite_value_mips_op_rsh16x16(v)
        }
        OP_RSH16X32 => {
            return rewrite_value_mips_op_rsh16x32(v)
        }
        OP_RSH16X64 => {
            return rewrite_value_mips_op_rsh16x64(v)
        }
        OP_RSH16X8 => {
            return rewrite_value_mips_op_rsh16x8(v)
        }
        OP_RSH32_UX16 => {
            return rewrite_value_mips_op_rsh32_ux16(v)
        }
        OP_RSH32_UX32 => {
            return rewrite_value_mips_op_rsh32_ux32(v)
        }
        OP_RSH32_UX64 => {
            return rewrite_value_mips_op_rsh32_ux64(v)
        }
        OP_RSH32_UX8 => {
            return rewrite_value_mips_op_rsh32_ux8(v)
        }
        OP_RSH32X16 => {
            return rewrite_value_mips_op_rsh32x16(v)
        }
        OP_RSH32X32 => {
            return rewrite_value_mips_op_rsh32x32(v)
        }
        OP_RSH32X64 => {
            return rewrite_value_mips_op_rsh32x64(v)
        }
        OP_RSH32X8 => {
            return rewrite_value_mips_op_rsh32x8(v)
        }
        OP_RSH8_UX16 => {
            return rewrite_value_mips_op_rsh8_ux16(v)
        }
        OP_RSH8_UX32 => {
            return rewrite_value_mips_op_rsh8_ux32(v)
        }
        OP_RSH8_UX64 => {
            return rewrite_value_mips_op_rsh8_ux64(v)
        }
        OP_RSH8_UX8 => {
            return rewrite_value_mips_op_rsh8_ux8(v)
        }
        OP_RSH8X16 => {
            return rewrite_value_mips_op_rsh8x16(v)
        }
        OP_RSH8X32 => {
            return rewrite_value_mips_op_rsh8x32(v)
        }
        OP_RSH8X64 => {
            return rewrite_value_mips_op_rsh8x64(v)
        }
        OP_RSH8X8 => {
            return rewrite_value_mips_op_rsh8x8(v)
        }
        OP_SELECT0 => {
            return rewrite_value_mips_op_select0(v)
        }
        OP_SELECT1 => {
            return rewrite_value_mips_op_select1(v)
        }
        OP_SIGN_EXT16TO32 => {
            v.op = OP_MIPSMOV_HREG
            return true
        }
        OP_SIGN_EXT8TO16 => {
            v.op = OP_MIPSMOV_BREG
            return true
        }
        OP_SIGN_EXT8TO32 => {
            v.op = OP_MIPSMOV_BREG
            return true
        }
        OP_SIGNMASK => {
            return rewrite_value_mips_op_signmask(v)
        }
        OP_SLICEMASK => {
            return rewrite_value_mips_op_slicemask(v)
        }
        OP_SQRT => {
            v.op = OP_MIPSSQRTD
            return true
        }
        OP_SQRT32 => {
            v.op = OP_MIPSSQRTF
            return true
        }
        OP_STATIC_CALL => {
            v.op = OP_MIPSCAL_LSTATIC
            return true
        }
        OP_STORE => {
            return rewrite_value_mips_op_store(v)
        }
        OP_SUB16 => {
            v.op = OP_MIPSSUB
            return true
        }
        OP_SUB32 => {
            v.op = OP_MIPSSUB
            return true
        }
        OP_SUB32_F => {
            v.op = OP_MIPSSUBF
            return true
        }
        OP_SUB32WITHCARRY => {
            return rewrite_value_mips_op_sub32withcarry(v)
        }
        OP_SUB64_F => {
            v.op = OP_MIPSSUBD
            return true
        }
        OP_SUB8 => {
            v.op = OP_MIPSSUB
            return true
        }
        OP_SUB_PTR => {
            v.op = OP_MIPSSUB
            return true
        }
        OP_TAIL_CALL => {
            v.op = OP_MIPSCAL_LTAIL
            return true
        }
        OP_TAIL_CALL_INTER => {
            v.op = OP_MIPSCAL_LTAILINTER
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
            v.op = OP_MIPS_LOWERED_WB
            return true
        }
        OP_XOR16 => {
            v.op = OP_MIPSXOR
            return true
        }
        OP_XOR32 => {
            v.op = OP_MIPSXOR
            return true
        }
        OP_XOR8 => {
            v.op = OP_MIPSXOR
            return true
        }
        OP_ZERO => {
            return rewrite_value_mips_op_zero(v)
        }
        OP_ZERO_EXT16TO32 => {
            v.op = OP_MIPSMOVH_UREG
            return true
        }
        OP_ZERO_EXT8TO16 => {
            v.op = OP_MIPSMOVB_UREG
            return true
        }
        OP_ZERO_EXT8TO32 => {
            v.op = OP_MIPSMOVB_UREG
            return true
        }
        OP_ZEROMASK => {
            return rewrite_value_mips_op_zeromask(v)
        }
    }
    return false
}

//go:linkname rewrite_value_mips_op_add32withcarry cmd/compile/internal/ssa.rewriteValueMIPS_OpAdd32withcarry
function rewrite_value_mips_op_add32withcarry(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        let c = v_2
        v.reset(OP_MIPSADD)
        let mutable v0 = b.new_value0(v.pos, OP_MIPSADD, t)
        v0.add_arg2(x, y)
        v.add_arg2(c, v0)
        return true
    }
}

//go:linkname rewrite_value_mips_op_addr cmd/compile/internal/ssa.rewriteValueMIPS_OpAddr
function rewrite_value_mips_op_addr(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let sym = aux_to_sym(v.aux)
        let base = v_0
        v.reset(OP_MIPSMOV_WADDR)
        v.aux = sym_to_aux(sym)
        v.add_arg(base)
        return true
    }
}

//go:linkname rewrite_value_mips_op_atomic_and8 cmd/compile/internal/ssa.rewriteValueMIPS_OpAtomicAnd8
function rewrite_value_mips_op_atomic_and8(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let config = b.func.config
    let typ = &b.func.config.types
    loop {
        let ptr = v_0
        let val = v_1
        let mem = v_2
        if not (not config.big_endian) {
            break
        }
        v.reset(OP_MIPS_LOWERED_ATOMIC_AND)
        let mutable v0 = b.new_value0(v.pos, OP_MIPSAND, typ.u_int32_ptr)
        let mutable v1 = b.new_value0(v.pos, OP_MIPSMOV_WCONST, typ.u_int32)
        v1.aux_int = int32_to_aux_int(~3)
        v0.add_arg2(v1, ptr)
        let mutable v2 = b.new_value0(v.pos, OP_MIPSOR, typ.u_int32)
        let mutable v3 = b.new_value0(v.pos, OP_MIPSSLL, typ.u_int32)
        let mutable v4 = b.new_value0(v.pos, OP_ZERO_EXT8TO32, typ.u_int32)
        v4.add_arg(val)
        let mutable v5 = b.new_value0(v.pos, OP_MIPSSL_LCONST, typ.u_int32)
        v5.aux_int = int32_to_aux_int(3)
        let mutable v6 = b.new_value0(v.pos, OP_MIPSAN_DCONST, typ.u_int32)
        v6.aux_int = int32_to_aux_int(3)
        v6.add_arg(ptr)
        v5.add_arg(v6)
        v3.add_arg2(v4, v5)
        let mutable v7 = b.new_value0(v.pos, OP_MIPSNOR, typ.u_int32)
        let mutable v8 = b.new_value0(v.pos, OP_MIPSMOV_WCONST, typ.u_int32)
        v8.aux_int = int32_to_aux_int(0)
        let mutable v9 = b.new_value0(v.pos, OP_MIPSSLL, typ.u_int32)
        let mutable v10 = b.new_value0(v.pos, OP_MIPSMOV_WCONST, typ.u_int32)
        v10.aux_int = int32_to_aux_int(0xff)
        v9.add_arg2(v10, v5)
        v7.add_arg2(v8, v9)
        v2.add_arg2(v3, v7)
        v.add_arg3(v0, v2, mem)
        return true
    }
    loop {
        let ptr = v_0
        let val = v_1
        let mem = v_2
        if not config.big_endian {
            break
        }
        v.reset(OP_MIPS_LOWERED_ATOMIC_AND)
        let mutable v0 = b.new_value0(v.pos, OP_MIPSAND, typ.u_int32_ptr)
        let mutable v1 = b.new_value0(v.pos, OP_MIPSMOV_WCONST, typ.u_int32)
        v1.aux_int = int32_to_aux_int(~3)
        v0.add_arg2(v1, ptr)
        let mutable v2 = b.new_value0(v.pos, OP_MIPSOR, typ.u_int32)
        let mutable v3 = b.new_value0(v.pos, OP_MIPSSLL, typ.u_int32)
        let mutable v4 = b.new_value0(v.pos, OP_ZERO_EXT8TO32, typ.u_int32)
        v4.add_arg(val)
        let mutable v5 = b.new_value0(v.pos, OP_MIPSSL_LCONST, typ.u_int32)
        v5.aux_int = int32_to_aux_int(3)
        let mutable v6 = b.new_value0(v.pos, OP_MIPSAN_DCONST, typ.u_int32)
        v6.aux_int = int32_to_aux_int(3)
        let mutable v7 = b.new_value0(v.pos, OP_MIPSXO_RCONST, typ.u_int32)
        v7.aux_int = int32_to_aux_int(3)
        v7.add_arg(ptr)
        v6.add_arg(v7)
        v5.add_arg(v6)
        v3.add_arg2(v4, v5)
        let mutable v8 = b.new_value0(v.pos, OP_MIPSNOR, typ.u_int32)
        let mutable v9 = b.new_value0(v.pos, OP_MIPSMOV_WCONST, typ.u_int32)
        v9.aux_int = int32_to_aux_int(0)
        let mutable v10 = b.new_value0(v.pos, OP_MIPSSLL, typ.u_int32)
        let mutable v11 = b.new_value0(v.pos, OP_MIPSMOV_WCONST, typ.u_int32)
        v11.aux_int = int32_to_aux_int(0xff)
        v10.add_arg2(v11, v5)
        v8.add_arg2(v9, v10)
        v2.add_arg2(v3, v8)
        v.add_arg3(v0, v2, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_mips_op_atomic_or8 cmd/compile/internal/ssa.rewriteValueMIPS_OpAtomicOr8
function rewrite_value_mips_op_atomic_or8(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let config = b.func.config
    let typ = &b.func.config.types
    loop {
        let ptr = v_0
        let val = v_1
        let mem = v_2
        if not (not config.big_endian) {
            break
        }
        v.reset(OP_MIPS_LOWERED_ATOMIC_OR)
        let mutable v0 = b.new_value0(v.pos, OP_MIPSAND, typ.u_int32_ptr)
        let mutable v1 = b.new_value0(v.pos, OP_MIPSMOV_WCONST, typ.u_int32)
        v1.aux_int = int32_to_aux_int(~3)
        v0.add_arg2(v1, ptr)
        let mutable v2 = b.new_value0(v.pos, OP_MIPSSLL, typ.u_int32)
        let mutable v3 = b.new_value0(v.pos, OP_ZERO_EXT8TO32, typ.u_int32)
        v3.add_arg(val)
        let mutable v4 = b.new_value0(v.pos, OP_MIPSSL_LCONST, typ.u_int32)
        v4.aux_int = int32_to_aux_int(3)
        let mutable v5 = b.new_value0(v.pos, OP_MIPSAN_DCONST, typ.u_int32)
        v5.aux_int = int32_to_aux_int(3)
        v5.add_arg(ptr)
        v4.add_arg(v5)
        v2.add_arg2(v3, v4)
        v.add_arg3(v0, v2, mem)
        return true
    }
    loop {
        let ptr = v_0
        let val = v_1
        let mem = v_2
        if not config.big_endian {
            break
        }
        v.reset(OP_MIPS_LOWERED_ATOMIC_OR)
        let mutable v0 = b.new_value0(v.pos, OP_MIPSAND, typ.u_int32_ptr)
        let mutable v1 = b.new_value0(v.pos, OP_MIPSMOV_WCONST, typ.u_int32)
        v1.aux_int = int32_to_aux_int(~3)
        v0.add_arg2(v1, ptr)
        let mutable v2 = b.new_value0(v.pos, OP_MIPSSLL, typ.u_int32)
        let mutable v3 = b.new_value0(v.pos, OP_ZERO_EXT8TO32, typ.u_int32)
        v3.add_arg(val)
        let mutable v4 = b.new_value0(v.pos, OP_MIPSSL_LCONST, typ.u_int32)
        v4.aux_int = int32_to_aux_int(3)
        let mutable v5 = b.new_value0(v.pos, OP_MIPSAN_DCONST, typ.u_int32)
        v5.aux_int = int32_to_aux_int(3)
        let mutable v6 = b.new_value0(v.pos, OP_MIPSXO_RCONST, typ.u_int32)
        v6.aux_int = int32_to_aux_int(3)
        v6.add_arg(ptr)
        v5.add_arg(v6)
        v4.add_arg(v5)
        v2.add_arg2(v3, v4)
        v.add_arg3(v0, v2, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_mips_op_avg32u cmd/compile/internal/ssa.rewriteValueMIPS_OpAvg32u
function rewrite_value_mips_op_avg32u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_MIPSADD)
        let mutable v0 = b.new_value0(v.pos, OP_MIPSSR_LCONST, t)
        v0.aux_int = int32_to_aux_int(1)
        let mutable v1 = b.new_value0(v.pos, OP_MIPSSUB, t)
        v1.add_arg2(x, y)
        v0.add_arg(v1)
        v.add_arg2(v0, y)
        return true
    }
}

//go:linkname rewrite_value_mips_op_bit_len16 cmd/compile/internal/ssa.rewriteValueMIPS_OpBitLen16
function rewrite_value_mips_op_bit_len16(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        v.reset(OP_BIT_LEN32)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT16TO32, typ.u_int32)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_mips_op_bit_len32 cmd/compile/internal/ssa.rewriteValueMIPS_OpBitLen32
function rewrite_value_mips_op_bit_len32(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let x = v_0
        v.reset(OP_MIPSSUB)
        let mutable v0 = b.new_value0(v.pos, OP_MIPSMOV_WCONST, typ.u_int32)
        v0.aux_int = int32_to_aux_int(32)
        let mutable v1 = b.new_value0(v.pos, OP_MIPSCLZ, t)
        v1.add_arg(x)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_mips_op_bit_len8 cmd/compile/internal/ssa.rewriteValueMIPS_OpBitLen8
function rewrite_value_mips_op_bit_len8(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        v.reset(OP_BIT_LEN32)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT8TO32, typ.u_int32)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_mips_op_com16 cmd/compile/internal/ssa.rewriteValueMIPS_OpCom16
function rewrite_value_mips_op_com16(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        v.reset(OP_MIPSNOR)
        let mutable v0 = b.new_value0(v.pos, OP_MIPSMOV_WCONST, typ.u_int32)
        v0.aux_int = int32_to_aux_int(0)
        v.add_arg2(v0, x)
        return true
    }
}

//go:linkname rewrite_value_mips_op_com32 cmd/compile/internal/ssa.rewriteValueMIPS_OpCom32
function rewrite_value_mips_op_com32(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        v.reset(OP_MIPSNOR)
        let mutable v0 = b.new_value0(v.pos, OP_MIPSMOV_WCONST, typ.u_int32)
        v0.aux_int = int32_to_aux_int(0)
        v.add_arg2(v0, x)
        return true
    }
}

//go:linkname rewrite_value_mips_op_com8 cmd/compile/internal/ssa.rewriteValueMIPS_OpCom8
function rewrite_value_mips_op_com8(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        v.reset(OP_MIPSNOR)
        let mutable v0 = b.new_value0(v.pos, OP_MIPSMOV_WCONST, typ.u_int32)
        v0.aux_int = int32_to_aux_int(0)
        v.add_arg2(v0, x)
        return true
    }
}

//go:linkname rewrite_value_mips_op_const16 cmd/compile/internal/ssa.rewriteValueMIPS_OpConst16
function rewrite_value_mips_op_const16(mutable v: &Value) -> boolean {
    loop {
        let val = aux_int_to_int16(v.aux_int)
        v.reset(OP_MIPSMOV_WCONST)
        v.aux_int = int32_to_aux_int(val as int32)
        return true
    }
}

//go:linkname rewrite_value_mips_op_const32 cmd/compile/internal/ssa.rewriteValueMIPS_OpConst32
function rewrite_value_mips_op_const32(mutable v: &Value) -> boolean {
    loop {
        let val = aux_int_to_int32(v.aux_int)
        v.reset(OP_MIPSMOV_WCONST)
        v.aux_int = int32_to_aux_int(val as int32)
        return true
    }
}

//go:linkname rewrite_value_mips_op_const8 cmd/compile/internal/ssa.rewriteValueMIPS_OpConst8
function rewrite_value_mips_op_const8(mutable v: &Value) -> boolean {
    loop {
        let val = aux_int_to_int8(v.aux_int)
        v.reset(OP_MIPSMOV_WCONST)
        v.aux_int = int32_to_aux_int(val as int32)
        return true
    }
}

//go:linkname rewrite_value_mips_op_const_bool cmd/compile/internal/ssa.rewriteValueMIPS_OpConstBool
function rewrite_value_mips_op_const_bool(mutable v: &Value) -> boolean {
    loop {
        let t = aux_int_to_bool(v.aux_int)
        v.reset(OP_MIPSMOV_WCONST)
        v.aux_int = int32_to_aux_int(b2i32(t))
        return true
    }
}

//go:linkname rewrite_value_mips_op_const_nil cmd/compile/internal/ssa.rewriteValueMIPS_OpConstNil
function rewrite_value_mips_op_const_nil(mutable v: &Value) -> boolean {
    loop {
        v.reset(OP_MIPSMOV_WCONST)
        v.aux_int = int32_to_aux_int(0)
        return true
    }
}

//go:linkname rewrite_value_mips_op_ctz16 cmd/compile/internal/ssa.rewriteValueMIPS_OpCtz16
function rewrite_value_mips_op_ctz16(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        v.reset(OP_CTZ32)
        let mutable v0 = b.new_value0(v.pos, OP_OR32, typ.u_int32)
        let mutable v1 = b.new_value0(v.pos, OP_MIPSMOV_WCONST, typ.u_int32)
        v1.aux_int = int32_to_aux_int(1 << 16)
        v0.add_arg2(x, v1)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_mips_op_ctz32 cmd/compile/internal/ssa.rewriteValueMIPS_OpCtz32
function rewrite_value_mips_op_ctz32(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let x = v_0
        v.reset(OP_MIPSSUB)
        let mutable v0 = b.new_value0(v.pos, OP_MIPSMOV_WCONST, typ.u_int32)
        v0.aux_int = int32_to_aux_int(32)
        let mutable v1 = b.new_value0(v.pos, OP_MIPSCLZ, t)
        let mutable v2 = b.new_value0(v.pos, OP_MIPSSU_BCONST, t)
        v2.aux_int = int32_to_aux_int(1)
        let mutable v3 = b.new_value0(v.pos, OP_MIPSAND, t)
        let mutable v4 = b.new_value0(v.pos, OP_MIPSNEG, t)
        v4.add_arg(x)
        v3.add_arg2(x, v4)
        v2.add_arg(v3)
        v1.add_arg(v2)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_mips_op_ctz8 cmd/compile/internal/ssa.rewriteValueMIPS_OpCtz8
function rewrite_value_mips_op_ctz8(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        v.reset(OP_CTZ32)
        let mutable v0 = b.new_value0(v.pos, OP_OR32, typ.u_int32)
        let mutable v1 = b.new_value0(v.pos, OP_MIPSMOV_WCONST, typ.u_int32)
        v1.aux_int = int32_to_aux_int(1 << 8)
        v0.add_arg2(x, v1)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_mips_op_div16 cmd/compile/internal/ssa.rewriteValueMIPS_OpDiv16
function rewrite_value_mips_op_div16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_SELECT1)
        let mutable v0 = b.new_value0(v.pos, OP_MIPSDIV, types::new_tuple(typ.int32, typ.int32))
        let mutable v1 = b.new_value0(v.pos, OP_SIGN_EXT16TO32, typ.int32)
        v1.add_arg(x)
        let mutable v2 = b.new_value0(v.pos, OP_SIGN_EXT16TO32, typ.int32)
        v2.add_arg(y)
        v0.add_arg2(v1, v2)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_mips_op_div16u cmd/compile/internal/ssa.rewriteValueMIPS_OpDiv16u
function rewrite_value_mips_op_div16u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_SELECT1)
        let mutable v0 = b.new_value0(v.pos, OP_MIPSDIVU, types::new_tuple(typ.u_int32, typ.u_int32))
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT16TO32, typ.u_int32)
        v1.add_arg(x)
        let mutable v2 = b.new_value0(v.pos, OP_ZERO_EXT16TO32, typ.u_int32)
        v2.add_arg(y)
        v0.add_arg2(v1, v2)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_mips_op_div32 cmd/compile/internal/ssa.rewriteValueMIPS_OpDiv32
function rewrite_value_mips_op_div32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_SELECT1)
        let mutable v0 = b.new_value0(v.pos, OP_MIPSDIV, types::new_tuple(typ.int32, typ.int32))
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_mips_op_div32u cmd/compile/internal/ssa.rewriteValueMIPS_OpDiv32u
function rewrite_value_mips_op_div32u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_SELECT1)
        let mutable v0 = b.new_value0(v.pos, OP_MIPSDIVU, types::new_tuple(typ.u_int32, typ.u_int32))
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_mips_op_div8 cmd/compile/internal/ssa.rewriteValueMIPS_OpDiv8
function rewrite_value_mips_op_div8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_SELECT1)
        let mutable v0 = b.new_value0(v.pos, OP_MIPSDIV, types::new_tuple(typ.int32, typ.int32))
        let mutable v1 = b.new_value0(v.pos, OP_SIGN_EXT8TO32, typ.int32)
        v1.add_arg(x)
        let mutable v2 = b.new_value0(v.pos, OP_SIGN_EXT8TO32, typ.int32)
        v2.add_arg(y)
        v0.add_arg2(v1, v2)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_mips_op_div8u cmd/compile/internal/ssa.rewriteValueMIPS_OpDiv8u
function rewrite_value_mips_op_div8u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_SELECT1)
        let mutable v0 = b.new_value0(v.pos, OP_MIPSDIVU, types::new_tuple(typ.u_int32, typ.u_int32))
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT8TO32, typ.u_int32)
        v1.add_arg(x)
        let mutable v2 = b.new_value0(v.pos, OP_ZERO_EXT8TO32, typ.u_int32)
        v2.add_arg(y)
        v0.add_arg2(v1, v2)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_mips_op_eq16 cmd/compile/internal/ssa.rewriteValueMIPS_OpEq16
function rewrite_value_mips_op_eq16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_MIPSSGT_UCONST)
        v.aux_int = int32_to_aux_int(1)
        let mutable v0 = b.new_value0(v.pos, OP_MIPSXOR, typ.u_int32)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT16TO32, typ.u_int32)
        v1.add_arg(x)
        let mutable v2 = b.new_value0(v.pos, OP_ZERO_EXT16TO32, typ.u_int32)
        v2.add_arg(y)
        v0.add_arg2(v1, v2)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_mips_op_eq32 cmd/compile/internal/ssa.rewriteValueMIPS_OpEq32
function rewrite_value_mips_op_eq32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_MIPSSGT_UCONST)
        v.aux_int = int32_to_aux_int(1)
        let mutable v0 = b.new_value0(v.pos, OP_MIPSXOR, typ.u_int32)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_mips_op_eq32_f cmd/compile/internal/ssa.rewriteValueMIPS_OpEq32F
function rewrite_value_mips_op_eq32_f(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_MIPSFP_FLAG_TRUE)
        let mutable v0 = b.new_value0(v.pos, OP_MIPSCMPEQF, types::type_flags)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_mips_op_eq64_f cmd/compile/internal/ssa.rewriteValueMIPS_OpEq64F
function rewrite_value_mips_op_eq64_f(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_MIPSFP_FLAG_TRUE)
        let mutable v0 = b.new_value0(v.pos, OP_MIPSCMPEQD, types::type_flags)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_mips_op_eq8 cmd/compile/internal/ssa.rewriteValueMIPS_OpEq8
function rewrite_value_mips_op_eq8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_MIPSSGT_UCONST)
        v.aux_int = int32_to_aux_int(1)
        let mutable v0 = b.new_value0(v.pos, OP_MIPSXOR, typ.u_int32)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT8TO32, typ.u_int32)
        v1.add_arg(x)
        let mutable v2 = b.new_value0(v.pos, OP_ZERO_EXT8TO32, typ.u_int32)
        v2.add_arg(y)
        v0.add_arg2(v1, v2)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_mips_op_eq_b cmd/compile/internal/ssa.rewriteValueMIPS_OpEqB
function rewrite_value_mips_op_eq_b(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_MIPSXO_RCONST)
        v.aux_int = int32_to_aux_int(1)
        let mutable v0 = b.new_value0(v.pos, OP_MIPSXOR, typ.bool)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_mips_op_eq_ptr cmd/compile/internal/ssa.rewriteValueMIPS_OpEqPtr
function rewrite_value_mips_op_eq_ptr(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_MIPSSGT_UCONST)
        v.aux_int = int32_to_aux_int(1)
        let mutable v0 = b.new_value0(v.pos, OP_MIPSXOR, typ.u_int32)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_mips_op_hmul32 cmd/compile/internal/ssa.rewriteValueMIPS_OpHmul32
function rewrite_value_mips_op_hmul32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_SELECT0)
        let mutable v0 = b.new_value0(v.pos, OP_MIPSMULT, types::new_tuple(typ.int32, typ.int32))
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_mips_op_hmul32u cmd/compile/internal/ssa.rewriteValueMIPS_OpHmul32u
function rewrite_value_mips_op_hmul32u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_SELECT0)
        let mutable v0 = b.new_value0(v.pos, OP_MIPSMULTU, types::new_tuple(typ.u_int32, typ.u_int32))
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_mips_op_is_in_bounds cmd/compile/internal/ssa.rewriteValueMIPS_OpIsInBounds
function rewrite_value_mips_op_is_in_bounds(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let idx = v_0
        let len = v_1
        v.reset(OP_MIPSSGTU)
        v.add_arg2(len, idx)
        return true
    }
}

//go:linkname rewrite_value_mips_op_is_non_nil cmd/compile/internal/ssa.rewriteValueMIPS_OpIsNonNil
function rewrite_value_mips_op_is_non_nil(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let ptr = v_0
        v.reset(OP_MIPSSGTU)
        let mutable v0 = b.new_value0(v.pos, OP_MIPSMOV_WCONST, typ.u_int32)
        v0.aux_int = int32_to_aux_int(0)
        v.add_arg2(ptr, v0)
        return true
    }
}

//go:linkname rewrite_value_mips_op_is_slice_in_bounds cmd/compile/internal/ssa.rewriteValueMIPS_OpIsSliceInBounds
function rewrite_value_mips_op_is_slice_in_bounds(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let idx = v_0
        let len = v_1
        v.reset(OP_MIPSXO_RCONST)
        v.aux_int = int32_to_aux_int(1)
        let mutable v0 = b.new_value0(v.pos, OP_MIPSSGTU, typ.bool)
        v0.add_arg2(idx, len)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_mips_op_leq16 cmd/compile/internal/ssa.rewriteValueMIPS_OpLeq16
function rewrite_value_mips_op_leq16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_MIPSXO_RCONST)
        v.aux_int = int32_to_aux_int(1)
        let mutable v0 = b.new_value0(v.pos, OP_MIPSSGT, typ.bool)
        let mutable v1 = b.new_value0(v.pos, OP_SIGN_EXT16TO32, typ.int32)
        v1.add_arg(x)
        let mutable v2 = b.new_value0(v.pos, OP_SIGN_EXT16TO32, typ.int32)
        v2.add_arg(y)
        v0.add_arg2(v1, v2)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_mips_op_leq16_u cmd/compile/internal/ssa.rewriteValueMIPS_OpLeq16U
function rewrite_value_mips_op_leq16_u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_MIPSXO_RCONST)
        v.aux_int = int32_to_aux_int(1)
        let mutable v0 = b.new_value0(v.pos, OP_MIPSSGTU, typ.bool)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT16TO32, typ.u_int32)
        v1.add_arg(x)
        let mutable v2 = b.new_value0(v.pos, OP_ZERO_EXT16TO32, typ.u_int32)
        v2.add_arg(y)
        v0.add_arg2(v1, v2)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_mips_op_leq32 cmd/compile/internal/ssa.rewriteValueMIPS_OpLeq32
function rewrite_value_mips_op_leq32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_MIPSXO_RCONST)
        v.aux_int = int32_to_aux_int(1)
        let mutable v0 = b.new_value0(v.pos, OP_MIPSSGT, typ.bool)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_mips_op_leq32_f cmd/compile/internal/ssa.rewriteValueMIPS_OpLeq32F
function rewrite_value_mips_op_leq32_f(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_MIPSFP_FLAG_TRUE)
        let mutable v0 = b.new_value0(v.pos, OP_MIPSCMPGEF, types::type_flags)
        v0.add_arg2(y, x)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_mips_op_leq32_u cmd/compile/internal/ssa.rewriteValueMIPS_OpLeq32U
function rewrite_value_mips_op_leq32_u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_MIPSXO_RCONST)
        v.aux_int = int32_to_aux_int(1)
        let mutable v0 = b.new_value0(v.pos, OP_MIPSSGTU, typ.bool)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_mips_op_leq64_f cmd/compile/internal/ssa.rewriteValueMIPS_OpLeq64F
function rewrite_value_mips_op_leq64_f(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_MIPSFP_FLAG_TRUE)
        let mutable v0 = b.new_value0(v.pos, OP_MIPSCMPGED, types::type_flags)
        v0.add_arg2(y, x)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_mips_op_leq8 cmd/compile/internal/ssa.rewriteValueMIPS_OpLeq8
function rewrite_value_mips_op_leq8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_MIPSXO_RCONST)
        v.aux_int = int32_to_aux_int(1)
        let mutable v0 = b.new_value0(v.pos, OP_MIPSSGT, typ.bool)
        let mutable v1 = b.new_value0(v.pos, OP_SIGN_EXT8TO32, typ.int32)
        v1.add_arg(x)
        let mutable v2 = b.new_value0(v.pos, OP_SIGN_EXT8TO32, typ.int32)
        v2.add_arg(y)
        v0.add_arg2(v1, v2)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_mips_op_leq8_u cmd/compile/internal/ssa.rewriteValueMIPS_OpLeq8U
function rewrite_value_mips_op_leq8_u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_MIPSXO_RCONST)
        v.aux_int = int32_to_aux_int(1)
        let mutable v0 = b.new_value0(v.pos, OP_MIPSSGTU, typ.bool)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT8TO32, typ.u_int32)
        v1.add_arg(x)
        let mutable v2 = b.new_value0(v.pos, OP_ZERO_EXT8TO32, typ.u_int32)
        v2.add_arg(y)
        v0.add_arg2(v1, v2)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_mips_op_less16 cmd/compile/internal/ssa.rewriteValueMIPS_OpLess16
function rewrite_value_mips_op_less16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_MIPSSGT)
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT16TO32, typ.int32)
        v0.add_arg(y)
        let mutable v1 = b.new_value0(v.pos, OP_SIGN_EXT16TO32, typ.int32)
        v1.add_arg(x)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_mips_op_less16_u cmd/compile/internal/ssa.rewriteValueMIPS_OpLess16U
function rewrite_value_mips_op_less16_u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_MIPSSGTU)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT16TO32, typ.u_int32)
        v0.add_arg(y)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT16TO32, typ.u_int32)
        v1.add_arg(x)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_mips_op_less32 cmd/compile/internal/ssa.rewriteValueMIPS_OpLess32
function rewrite_value_mips_op_less32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_MIPSSGT)
        v.add_arg2(y, x)
        return true
    }
}

//go:linkname rewrite_value_mips_op_less32_f cmd/compile/internal/ssa.rewriteValueMIPS_OpLess32F
function rewrite_value_mips_op_less32_f(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_MIPSFP_FLAG_TRUE)
        let mutable v0 = b.new_value0(v.pos, OP_MIPSCMPGTF, types::type_flags)
        v0.add_arg2(y, x)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_mips_op_less32_u cmd/compile/internal/ssa.rewriteValueMIPS_OpLess32U
function rewrite_value_mips_op_less32_u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_MIPSSGTU)
        v.add_arg2(y, x)
        return true
    }
}

//go:linkname rewrite_value_mips_op_less64_f cmd/compile/internal/ssa.rewriteValueMIPS_OpLess64F
function rewrite_value_mips_op_less64_f(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_MIPSFP_FLAG_TRUE)
        let mutable v0 = b.new_value0(v.pos, OP_MIPSCMPGTD, types::type_flags)
        v0.add_arg2(y, x)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_mips_op_less8 cmd/compile/internal/ssa.rewriteValueMIPS_OpLess8
function rewrite_value_mips_op_less8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_MIPSSGT)
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT8TO32, typ.int32)
        v0.add_arg(y)
        let mutable v1 = b.new_value0(v.pos, OP_SIGN_EXT8TO32, typ.int32)
        v1.add_arg(x)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_mips_op_less8_u cmd/compile/internal/ssa.rewriteValueMIPS_OpLess8U
function rewrite_value_mips_op_less8_u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_MIPSSGTU)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT8TO32, typ.u_int32)
        v0.add_arg(y)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT8TO32, typ.u_int32)
        v1.add_arg(x)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_mips_op_load cmd/compile/internal/ssa.rewriteValueMIPS_OpLoad
function rewrite_value_mips_op_load(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let mutable t = v.type
        let ptr = v_0
        let mem = v_1
        if not t.is_boolean() {
            break
        }
        v.reset(OP_MIPSMOVB_ULOAD)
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
        v.reset(OP_MIPSMOV_BLOAD)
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
        v.reset(OP_MIPSMOVB_ULOAD)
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
        v.reset(OP_MIPSMOV_HLOAD)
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
        v.reset(OP_MIPSMOVH_ULOAD)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let t = v.type
        let ptr = v_0
        let mem = v_1
        if not (is32_bit_int(t) or is_ptr(t)) {
            break
        }
        v.reset(OP_MIPSMOV_WLOAD)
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
        v.reset(OP_MIPSMOV_FLOAD)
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
        v.reset(OP_MIPSMOV_DLOAD)
        v.add_arg2(ptr, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_mips_op_local_addr cmd/compile/internal/ssa.rewriteValueMIPS_OpLocalAddr
function rewrite_value_mips_op_local_addr(mutable v: &Value) -> boolean {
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
        v.reset(OP_MIPSMOV_WADDR)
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
        v.reset(OP_MIPSMOV_WADDR)
        v.aux = sym_to_aux(sym)
        v.add_arg(base)
        return true
    }
    return false
}

//go:linkname rewrite_value_mips_op_lsh16x16 cmd/compile/internal/ssa.rewriteValueMIPS_OpLsh16x16
function rewrite_value_mips_op_lsh16x16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_MIPSCMOVZ)
        let mutable v0 = b.new_value0(v.pos, OP_MIPSSLL, t)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT16TO32, typ.u_int32)
        v1.add_arg(y)
        v0.add_arg2(x, v1)
        let mutable v2 = b.new_value0(v.pos, OP_MIPSMOV_WCONST, typ.u_int32)
        v2.aux_int = int32_to_aux_int(0)
        let mutable v3 = b.new_value0(v.pos, OP_MIPSSGT_UCONST, typ.bool)
        v3.aux_int = int32_to_aux_int(32)
        v3.add_arg(v1)
        v.add_arg3(v0, v2, v3)
        return true
    }
}

//go:linkname rewrite_value_mips_op_lsh16x32 cmd/compile/internal/ssa.rewriteValueMIPS_OpLsh16x32
function rewrite_value_mips_op_lsh16x32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_MIPSCMOVZ)
        let mutable v0 = b.new_value0(v.pos, OP_MIPSSLL, t)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_MIPSMOV_WCONST, typ.u_int32)
        v1.aux_int = int32_to_aux_int(0)
        let mutable v2 = b.new_value0(v.pos, OP_MIPSSGT_UCONST, typ.bool)
        v2.aux_int = int32_to_aux_int(32)
        v2.add_arg(y)
        v.add_arg3(v0, v1, v2)
        return true
    }
}

//go:linkname rewrite_value_mips_op_lsh16x64 cmd/compile/internal/ssa.rewriteValueMIPS_OpLsh16x64
function rewrite_value_mips_op_lsh16x64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if v_1.op != OP_CONST64 {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        if not (c as uint32 < 16) {
            break
        }
        v.reset(OP_MIPSSL_LCONST)
        v.aux_int = int32_to_aux_int(c as int32)
        v.add_arg(x)
        return true
    }
    loop {
        if v_1.op != OP_CONST64 {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        if not (c as uint32 >= 16) {
            break
        }
        v.reset(OP_MIPSMOV_WCONST)
        v.aux_int = int32_to_aux_int(0)
        return true
    }
    return false
}

//go:linkname rewrite_value_mips_op_lsh16x8 cmd/compile/internal/ssa.rewriteValueMIPS_OpLsh16x8
function rewrite_value_mips_op_lsh16x8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_MIPSCMOVZ)
        let mutable v0 = b.new_value0(v.pos, OP_MIPSSLL, t)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT8TO32, typ.u_int32)
        v1.add_arg(y)
        v0.add_arg2(x, v1)
        let mutable v2 = b.new_value0(v.pos, OP_MIPSMOV_WCONST, typ.u_int32)
        v2.aux_int = int32_to_aux_int(0)
        let mutable v3 = b.new_value0(v.pos, OP_MIPSSGT_UCONST, typ.bool)
        v3.aux_int = int32_to_aux_int(32)
        v3.add_arg(v1)
        v.add_arg3(v0, v2, v3)
        return true
    }
}

//go:linkname rewrite_value_mips_op_lsh32x16 cmd/compile/internal/ssa.rewriteValueMIPS_OpLsh32x16
function rewrite_value_mips_op_lsh32x16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_MIPSCMOVZ)
        let mutable v0 = b.new_value0(v.pos, OP_MIPSSLL, t)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT16TO32, typ.u_int32)
        v1.add_arg(y)
        v0.add_arg2(x, v1)
        let mutable v2 = b.new_value0(v.pos, OP_MIPSMOV_WCONST, typ.u_int32)
        v2.aux_int = int32_to_aux_int(0)
        let mutable v3 = b.new_value0(v.pos, OP_MIPSSGT_UCONST, typ.bool)
        v3.aux_int = int32_to_aux_int(32)
        v3.add_arg(v1)
        v.add_arg3(v0, v2, v3)
        return true
    }
}

//go:linkname rewrite_value_mips_op_lsh32x32 cmd/compile/internal/ssa.rewriteValueMIPS_OpLsh32x32
function rewrite_value_mips_op_lsh32x32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_MIPSCMOVZ)
        let mutable v0 = b.new_value0(v.pos, OP_MIPSSLL, t)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_MIPSMOV_WCONST, typ.u_int32)
        v1.aux_int = int32_to_aux_int(0)
        let mutable v2 = b.new_value0(v.pos, OP_MIPSSGT_UCONST, typ.bool)
        v2.aux_int = int32_to_aux_int(32)
        v2.add_arg(y)
        v.add_arg3(v0, v1, v2)
        return true
    }
}

//go:linkname rewrite_value_mips_op_lsh32x64 cmd/compile/internal/ssa.rewriteValueMIPS_OpLsh32x64
function rewrite_value_mips_op_lsh32x64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if v_1.op != OP_CONST64 {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        if not (c as uint32 < 32) {
            break
        }
        v.reset(OP_MIPSSL_LCONST)
        v.aux_int = int32_to_aux_int(c as int32)
        v.add_arg(x)
        return true
    }
    loop {
        if v_1.op != OP_CONST64 {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        if not (c as uint32 >= 32) {
            break
        }
        v.reset(OP_MIPSMOV_WCONST)
        v.aux_int = int32_to_aux_int(0)
        return true
    }
    return false
}

//go:linkname rewrite_value_mips_op_lsh32x8 cmd/compile/internal/ssa.rewriteValueMIPS_OpLsh32x8
function rewrite_value_mips_op_lsh32x8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_MIPSCMOVZ)
        let mutable v0 = b.new_value0(v.pos, OP_MIPSSLL, t)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT8TO32, typ.u_int32)
        v1.add_arg(y)
        v0.add_arg2(x, v1)
        let mutable v2 = b.new_value0(v.pos, OP_MIPSMOV_WCONST, typ.u_int32)
        v2.aux_int = int32_to_aux_int(0)
        let mutable v3 = b.new_value0(v.pos, OP_MIPSSGT_UCONST, typ.bool)
        v3.aux_int = int32_to_aux_int(32)
        v3.add_arg(v1)
        v.add_arg3(v0, v2, v3)
        return true
    }
}

//go:linkname rewrite_value_mips_op_lsh8x16 cmd/compile/internal/ssa.rewriteValueMIPS_OpLsh8x16
function rewrite_value_mips_op_lsh8x16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_MIPSCMOVZ)
        let mutable v0 = b.new_value0(v.pos, OP_MIPSSLL, t)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT16TO32, typ.u_int32)
        v1.add_arg(y)
        v0.add_arg2(x, v1)
        let mutable v2 = b.new_value0(v.pos, OP_MIPSMOV_WCONST, typ.u_int32)
        v2.aux_int = int32_to_aux_int(0)
        let mutable v3 = b.new_value0(v.pos, OP_MIPSSGT_UCONST, typ.bool)
        v3.aux_int = int32_to_aux_int(32)
        v3.add_arg(v1)
        v.add_arg3(v0, v2, v3)
        return true
    }
}

//go:linkname rewrite_value_mips_op_lsh8x32 cmd/compile/internal/ssa.rewriteValueMIPS_OpLsh8x32
function rewrite_value_mips_op_lsh8x32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_MIPSCMOVZ)
        let mutable v0 = b.new_value0(v.pos, OP_MIPSSLL, t)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_MIPSMOV_WCONST, typ.u_int32)
        v1.aux_int = int32_to_aux_int(0)
        let mutable v2 = b.new_value0(v.pos, OP_MIPSSGT_UCONST, typ.bool)
        v2.aux_int = int32_to_aux_int(32)
        v2.add_arg(y)
        v.add_arg3(v0, v1, v2)
        return true
    }
}

//go:linkname rewrite_value_mips_op_lsh8x64 cmd/compile/internal/ssa.rewriteValueMIPS_OpLsh8x64
function rewrite_value_mips_op_lsh8x64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if v_1.op != OP_CONST64 {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        if not (c as uint32 < 8) {
            break
        }
        v.reset(OP_MIPSSL_LCONST)
        v.aux_int = int32_to_aux_int(c as int32)
        v.add_arg(x)
        return true
    }
    loop {
        if v_1.op != OP_CONST64 {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        if not (c as uint32 >= 8) {
            break
        }
        v.reset(OP_MIPSMOV_WCONST)
        v.aux_int = int32_to_aux_int(0)
        return true
    }
    return false
}

//go:linkname rewrite_value_mips_op_lsh8x8 cmd/compile/internal/ssa.rewriteValueMIPS_OpLsh8x8
function rewrite_value_mips_op_lsh8x8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_MIPSCMOVZ)
        let mutable v0 = b.new_value0(v.pos, OP_MIPSSLL, t)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT8TO32, typ.u_int32)
        v1.add_arg(y)
        v0.add_arg2(x, v1)
        let mutable v2 = b.new_value0(v.pos, OP_MIPSMOV_WCONST, typ.u_int32)
        v2.aux_int = int32_to_aux_int(0)
        let mutable v3 = b.new_value0(v.pos, OP_MIPSSGT_UCONST, typ.bool)
        v3.aux_int = int32_to_aux_int(32)
        v3.add_arg(v1)
        v.add_arg3(v0, v2, v3)
        return true
    }
}

//go:linkname rewrite_value_mips_op_mipsadd cmd/compile/internal/ssa.rewriteValueMIPS_OpMIPSADD
function rewrite_value_mips_op_mipsadd(mutable v: &Value) -> boolean {
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                if v_1.op != OP_MIPSMOV_WCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let mutable t = v_1.type
                let c = aux_int_to_int32(v_1.aux_int)
                if not (not t.is_ptr()) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_MIPSAD_DCONST)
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
                if v_1.op != OP_MIPSNEG {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let y = v_1.args[0]
                v.reset(OP_MIPSSUB)
                v.add_arg2(x, y)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    return false
}

//go:linkname rewrite_value_mips_op_mipsad_dconst cmd/compile/internal/ssa.rewriteValueMIPS_OpMIPSADDconst
function rewrite_value_mips_op_mipsad_dconst(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_MIPSMOV_WADDR {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym = aux_to_sym(v_0.aux)
        let ptr = v_0.args[0]
        v.reset(OP_MIPSMOV_WADDR)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(sym)
        v.add_arg(ptr)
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
        if v_0.op != OP_MIPSMOV_WCONST {
            break
        }
        let d = aux_int_to_int32(v_0.aux_int)
        v.reset(OP_MIPSMOV_WCONST)
        v.aux_int = int32_to_aux_int((c + d) as int32)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_MIPSAD_DCONST {
            break
        }
        let d = aux_int_to_int32(v_0.aux_int)
        let x = v_0.args[0]
        v.reset(OP_MIPSAD_DCONST)
        v.aux_int = int32_to_aux_int(c + d)
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_MIPSSU_BCONST {
            break
        }
        let d = aux_int_to_int32(v_0.aux_int)
        let x = v_0.args[0]
        v.reset(OP_MIPSAD_DCONST)
        v.aux_int = int32_to_aux_int(c - d)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_mips_op_mipsand cmd/compile/internal/ssa.rewriteValueMIPS_OpMIPSAND
function rewrite_value_mips_op_mipsand(mutable v: &Value) -> boolean {
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    let mutable b = v.block
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                if v_1.op != OP_MIPSMOV_WCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int32(v_1.aux_int)
                v.reset(OP_MIPSAN_DCONST)
                v.aux_int = int32_to_aux_int(c)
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
                if v_0.op != OP_MIPSSGT_UCONST or aux_int_to_int32(v_0.aux_int) != 1 {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let x = v_0.args[0]
                if v_1.op != OP_MIPSSGT_UCONST or aux_int_to_int32(v_1.aux_int) != 1 {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let y = v_1.args[0]
                v.reset(OP_MIPSSGT_UCONST)
                v.aux_int = int32_to_aux_int(1)
                let mutable v0 = b.new_value0(v.pos, OP_MIPSOR, x.type)
                v0.add_arg2(x, y)
                v.add_arg(v0)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    return false
}

//go:linkname rewrite_value_mips_op_mipsan_dconst cmd/compile/internal/ssa.rewriteValueMIPS_OpMIPSANDconst
function rewrite_value_mips_op_mipsan_dconst(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if aux_int_to_int32(v.aux_int) != 0 {
            break
        }
        v.reset(OP_MIPSMOV_WCONST)
        v.aux_int = int32_to_aux_int(0)
        return true
    }
    loop {
        if aux_int_to_int32(v.aux_int) != -1 {
            break
        }
        let x = v_0
        v.copy_of(x)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_MIPSMOV_WCONST {
            break
        }
        let d = aux_int_to_int32(v_0.aux_int)
        v.reset(OP_MIPSMOV_WCONST)
        v.aux_int = int32_to_aux_int(c & d)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_MIPSAN_DCONST {
            break
        }
        let d = aux_int_to_int32(v_0.aux_int)
        let x = v_0.args[0]
        v.reset(OP_MIPSAN_DCONST)
        v.aux_int = int32_to_aux_int(c & d)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_mips_op_mipscmovz cmd/compile/internal/ssa.rewriteValueMIPS_OpMIPSCMOVZ
function rewrite_value_mips_op_mipscmovz(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let f = v_1
        if v_2.op != OP_MIPSMOV_WCONST or aux_int_to_int32(v_2.aux_int) != 0 {
            break
        }
        v.copy_of(f)
        return true
    }
    loop {
        let a = v_0
        if v_2.op != OP_MIPSMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_2.aux_int)
        if not (c != 0) {
            break
        }
        v.copy_of(a)
        return true
    }
    loop {
        let a = v_0
        if v_1.op != OP_MIPSMOV_WCONST or aux_int_to_int32(v_1.aux_int) != 0 {
            break
        }
        let c = v_2
        v.reset(OP_MIPSCMOV_ZZERO)
        v.add_arg2(a, c)
        return true
    }
    return false
}

//go:linkname rewrite_value_mips_op_mipscmov_zzero cmd/compile/internal/ssa.rewriteValueMIPS_OpMIPSCMOVZzero
function rewrite_value_mips_op_mipscmov_zzero(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        if v_1.op != OP_MIPSMOV_WCONST or aux_int_to_int32(v_1.aux_int) != 0 {
            break
        }
        v.reset(OP_MIPSMOV_WCONST)
        v.aux_int = int32_to_aux_int(0)
        return true
    }
    loop {
        let a = v_0
        if v_1.op != OP_MIPSMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        if not (c != 0) {
            break
        }
        v.copy_of(a)
        return true
    }
    return false
}

//go:linkname rewrite_value_mips_op_mips_lowered_atomic_add cmd/compile/internal/ssa.rewriteValueMIPS_OpMIPSLoweredAtomicAdd
function rewrite_value_mips_op_mips_lowered_atomic_add(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let ptr = v_0
        if v_1.op != OP_MIPSMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        let mem = v_2
        if not is16_bit(c as int64) {
            break
        }
        v.reset(OP_MIPS_LOWERED_ATOMIC_ADDCONST)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg2(ptr, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_mips_op_mips_lowered_atomic_store32 cmd/compile/internal/ssa.rewriteValueMIPS_OpMIPSLoweredAtomicStore32
function rewrite_value_mips_op_mips_lowered_atomic_store32(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let ptr = v_0
        if v_1.op != OP_MIPSMOV_WCONST or aux_int_to_int32(v_1.aux_int) != 0 {
            break
        }
        let mem = v_2
        v.reset(OP_MIPS_LOWERED_ATOMIC_STOREZERO)
        v.add_arg2(ptr, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_mips_op_mips_lowered_panic_bounds_rc cmd/compile/internal/ssa.rewriteValueMIPS_OpMIPSLoweredPanicBoundsRC
function rewrite_value_mips_op_mips_lowered_panic_bounds_rc(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let kind = aux_int_to_int64(v.aux_int)
        let p = aux_to_panic_bounds_c(v.aux)
        if v_0.op != OP_MIPSMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let mem = v_1
        v.reset(OP_MIPS_LOWERED_PANIC_BOUNDS_CC)
        v.aux_int = int64_to_aux_int(kind)
        v.aux = panic_bounds_cc_to_aux(PanicBoundsCC { cx: c as int64, cy: p.c })
        v.add_arg(mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_mips_op_mips_lowered_panic_bounds_rr cmd/compile/internal/ssa.rewriteValueMIPS_OpMIPSLoweredPanicBoundsRR
function rewrite_value_mips_op_mips_lowered_panic_bounds_rr(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let kind = aux_int_to_int64(v.aux_int)
        let x = v_0
        if v_1.op != OP_MIPSMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        let mem = v_2
        v.reset(OP_MIPS_LOWERED_PANIC_BOUNDS_RC)
        v.aux_int = int64_to_aux_int(kind)
        v.aux = panic_bounds_c_to_aux(PanicBoundsC { c: c as int64 })
        v.add_arg2(x, mem)
        return true
    }
    loop {
        let kind = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_MIPSMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let y = v_1
        let mem = v_2
        v.reset(OP_MIPS_LOWERED_PANIC_BOUNDS_CR)
        v.aux_int = int64_to_aux_int(kind)
        v.aux = panic_bounds_c_to_aux(PanicBoundsC { c: c as int64 })
        v.add_arg2(y, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_mips_op_mips_lowered_panic_extend_rc cmd/compile/internal/ssa.rewriteValueMIPS_OpMIPSLoweredPanicExtendRC
function rewrite_value_mips_op_mips_lowered_panic_extend_rc(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let kind = aux_int_to_int64(v.aux_int)
        let p = aux_to_panic_bounds_c(v.aux)
        if v_0.op != OP_MIPSMOV_WCONST {
            break
        }
        let hi = aux_int_to_int32(v_0.aux_int)
        if v_1.op != OP_MIPSMOV_WCONST {
            break
        }
        let lo = aux_int_to_int32(v_1.aux_int)
        let mem = v_2
        v.reset(OP_MIPS_LOWERED_PANIC_BOUNDS_CC)
        v.aux_int = int64_to_aux_int(kind)
        v.aux = panic_bounds_cc_to_aux(PanicBoundsCC { cx: ((hi as int64) << 32) + (lo as uint32 as int64), cy: p.c })
        v.add_arg(mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_mips_op_mips_lowered_panic_extend_rr cmd/compile/internal/ssa.rewriteValueMIPS_OpMIPSLoweredPanicExtendRR
function rewrite_value_mips_op_mips_lowered_panic_extend_rr(mutable v: &Value) -> boolean {
    let v_3 = v.args[3]
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let kind = aux_int_to_int64(v.aux_int)
        let hi = v_0
        let lo = v_1
        if v_2.op != OP_MIPSMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_2.aux_int)
        let mem = v_3
        v.reset(OP_MIPS_LOWERED_PANIC_EXTEND_RC)
        v.aux_int = int64_to_aux_int(kind)
        v.aux = panic_bounds_c_to_aux(PanicBoundsC { c: c as int64 })
        v.add_arg3(hi, lo, mem)
        return true
    }
    loop {
        let kind = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_MIPSMOV_WCONST {
            break
        }
        let hi = aux_int_to_int32(v_0.aux_int)
        if v_1.op != OP_MIPSMOV_WCONST {
            break
        }
        let lo = aux_int_to_int32(v_1.aux_int)
        let y = v_2
        let mem = v_3
        v.reset(OP_MIPS_LOWERED_PANIC_BOUNDS_CR)
        v.aux_int = int64_to_aux_int(kind)
        v.aux = panic_bounds_c_to_aux(PanicBoundsC { c: ((hi as int64) << 32) + (lo as uint32 as int64) })
        v.add_arg2(y, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_mips_op_mipsmovb_uload cmd/compile/internal/ssa.rewriteValueMIPS_OpMIPSMOVBUload
function rewrite_value_mips_op_mipsmovb_uload(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let x = v_0
        if x.op != OP_MIPSAD_DCONST {
            break
        }
        let off2 = aux_int_to_int32(x.aux_int)
        let ptr = x.args[0]
        let mem = v_1
        if not (is16_bit((off1 + off2) as int64) or x.uses == 1) {
            break
        }
        v.reset(OP_MIPSMOVB_ULOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(sym)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP_MIPSMOV_WADDR {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let ptr = v_0.args[0]
        let mem = v_1
        if not can_merge_sym(sym1, sym2) {
            break
        }
        v.reset(OP_MIPSMOVB_ULOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_MIPSMOV_BSTORE {
            break
        }
        let off2 = aux_int_to_int32(v_1.aux_int)
        let sym2 = aux_to_sym(v_1.aux)
        let x = v_1.args[1]
        let ptr2 = v_1.args[0]
        if not (sym == sym2 and off == off2 and is_same_ptr(ptr, ptr2)) {
            break
        }
        v.reset(OP_MIPSMOVB_UREG)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_mips_op_mipsmovb_ureg cmd/compile/internal/ssa.rewriteValueMIPS_OpMIPSMOVBUreg
function rewrite_value_mips_op_mipsmovb_ureg(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        if x.op != OP_MIPSMOVB_ULOAD {
            break
        }
        v.reset(OP_MIPSMOV_WREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_MIPSMOVB_UREG {
            break
        }
        v.reset(OP_MIPSMOV_WREG)
        v.add_arg(x)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        if x.op != OP_MIPSMOV_BLOAD {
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
        let mutable v0 = b.new_value0(x.pos, OP_MIPSMOVB_ULOAD, t)
        v.copy_of(v0)
        v0.aux_int = int32_to_aux_int(off)
        v0.aux = sym_to_aux(sym)
        v0.add_arg2(ptr, mem)
        return true
    }
    loop {
        if v_0.op != OP_MIPSAN_DCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_0.args[0]
        v.reset(OP_MIPSAN_DCONST)
        v.aux_int = int32_to_aux_int(c & 0xff)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_MIPSMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        v.reset(OP_MIPSMOV_WCONST)
        v.aux_int = int32_to_aux_int(c as uint8 as int32)
        return true
    }
    return false
}

//go:linkname rewrite_value_mips_op_mipsmov_bload cmd/compile/internal/ssa.rewriteValueMIPS_OpMIPSMOVBload
function rewrite_value_mips_op_mipsmov_bload(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let x = v_0
        if x.op != OP_MIPSAD_DCONST {
            break
        }
        let off2 = aux_int_to_int32(x.aux_int)
        let ptr = x.args[0]
        let mem = v_1
        if not (is16_bit((off1 + off2) as int64) or x.uses == 1) {
            break
        }
        v.reset(OP_MIPSMOV_BLOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(sym)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP_MIPSMOV_WADDR {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let ptr = v_0.args[0]
        let mem = v_1
        if not can_merge_sym(sym1, sym2) {
            break
        }
        v.reset(OP_MIPSMOV_BLOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_MIPSMOV_BSTORE {
            break
        }
        let off2 = aux_int_to_int32(v_1.aux_int)
        let sym2 = aux_to_sym(v_1.aux)
        let x = v_1.args[1]
        let ptr2 = v_1.args[0]
        if not (sym == sym2 and off == off2 and is_same_ptr(ptr, ptr2)) {
            break
        }
        v.reset(OP_MIPSMOV_BREG)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_mips_op_mipsmov_breg cmd/compile/internal/ssa.rewriteValueMIPS_OpMIPSMOVBreg
function rewrite_value_mips_op_mipsmov_breg(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        if x.op != OP_MIPSMOV_BLOAD {
            break
        }
        v.reset(OP_MIPSMOV_WREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_MIPSMOV_BREG {
            break
        }
        v.reset(OP_MIPSMOV_WREG)
        v.add_arg(x)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        if x.op != OP_MIPSMOVB_ULOAD {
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
        let mutable v0 = b.new_value0(x.pos, OP_MIPSMOV_BLOAD, t)
        v.copy_of(v0)
        v0.aux_int = int32_to_aux_int(off)
        v0.aux = sym_to_aux(sym)
        v0.add_arg2(ptr, mem)
        return true
    }
    loop {
        if v_0.op != OP_MIPSAN_DCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_0.args[0]
        if not (c & 0x80 == 0) {
            break
        }
        v.reset(OP_MIPSAN_DCONST)
        v.aux_int = int32_to_aux_int(c & 0x7f)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_MIPSMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        v.reset(OP_MIPSMOV_WCONST)
        v.aux_int = int32_to_aux_int(c as int8 as int32)
        return true
    }
    return false
}

//go:linkname rewrite_value_mips_op_mipsmov_bstore cmd/compile/internal/ssa.rewriteValueMIPS_OpMIPSMOVBstore
function rewrite_value_mips_op_mipsmov_bstore(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let x = v_0
        if x.op != OP_MIPSAD_DCONST {
            break
        }
        let off2 = aux_int_to_int32(x.aux_int)
        let ptr = x.args[0]
        let val = v_1
        let mem = v_2
        if not (is16_bit((off1 + off2) as int64) or x.uses == 1) {
            break
        }
        v.reset(OP_MIPSMOV_BSTORE)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, val, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP_MIPSMOV_WADDR {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let ptr = v_0.args[0]
        let val = v_1
        let mem = v_2
        if not can_merge_sym(sym1, sym2) {
            break
        }
        v.reset(OP_MIPSMOV_BSTORE)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg3(ptr, val, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_MIPSMOV_WCONST or aux_int_to_int32(v_1.aux_int) != 0 {
            break
        }
        let mem = v_2
        v.reset(OP_MIPSMOV_BSTOREZERO)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_MIPSMOV_BREG {
            break
        }
        let x = v_1.args[0]
        let mem = v_2
        v.reset(OP_MIPSMOV_BSTORE)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, x, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_MIPSMOVB_UREG {
            break
        }
        let x = v_1.args[0]
        let mem = v_2
        v.reset(OP_MIPSMOV_BSTORE)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, x, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_MIPSMOV_HREG {
            break
        }
        let x = v_1.args[0]
        let mem = v_2
        v.reset(OP_MIPSMOV_BSTORE)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, x, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_MIPSMOVH_UREG {
            break
        }
        let x = v_1.args[0]
        let mem = v_2
        v.reset(OP_MIPSMOV_BSTORE)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, x, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_MIPSMOV_WREG {
            break
        }
        let x = v_1.args[0]
        let mem = v_2
        v.reset(OP_MIPSMOV_BSTORE)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, x, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_mips_op_mipsmov_bstorezero cmd/compile/internal/ssa.rewriteValueMIPS_OpMIPSMOVBstorezero
function rewrite_value_mips_op_mipsmov_bstorezero(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let x = v_0
        if x.op != OP_MIPSAD_DCONST {
            break
        }
        let off2 = aux_int_to_int32(x.aux_int)
        let ptr = x.args[0]
        let mem = v_1
        if not (is16_bit((off1 + off2) as int64) or x.uses == 1) {
            break
        }
        v.reset(OP_MIPSMOV_BSTOREZERO)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(sym)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP_MIPSMOV_WADDR {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let ptr = v_0.args[0]
        let mem = v_1
        if not can_merge_sym(sym1, sym2) {
            break
        }
        v.reset(OP_MIPSMOV_BSTOREZERO)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg2(ptr, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_mips_op_mipsmov_dload cmd/compile/internal/ssa.rewriteValueMIPS_OpMIPSMOVDload
function rewrite_value_mips_op_mipsmov_dload(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let x = v_0
        if x.op != OP_MIPSAD_DCONST {
            break
        }
        let off2 = aux_int_to_int32(x.aux_int)
        let ptr = x.args[0]
        let mem = v_1
        if not (is16_bit((off1 + off2) as int64) or x.uses == 1) {
            break
        }
        v.reset(OP_MIPSMOV_DLOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(sym)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP_MIPSMOV_WADDR {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let ptr = v_0.args[0]
        let mem = v_1
        if not can_merge_sym(sym1, sym2) {
            break
        }
        v.reset(OP_MIPSMOV_DLOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_MIPSMOV_DSTORE {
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
    return false
}

//go:linkname rewrite_value_mips_op_mipsmov_dstore cmd/compile/internal/ssa.rewriteValueMIPS_OpMIPSMOVDstore
function rewrite_value_mips_op_mipsmov_dstore(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let x = v_0
        if x.op != OP_MIPSAD_DCONST {
            break
        }
        let off2 = aux_int_to_int32(x.aux_int)
        let ptr = x.args[0]
        let val = v_1
        let mem = v_2
        if not (is16_bit((off1 + off2) as int64) or x.uses == 1) {
            break
        }
        v.reset(OP_MIPSMOV_DSTORE)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, val, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP_MIPSMOV_WADDR {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let ptr = v_0.args[0]
        let val = v_1
        let mem = v_2
        if not can_merge_sym(sym1, sym2) {
            break
        }
        v.reset(OP_MIPSMOV_DSTORE)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg3(ptr, val, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_mips_op_mipsmov_fload cmd/compile/internal/ssa.rewriteValueMIPS_OpMIPSMOVFload
function rewrite_value_mips_op_mipsmov_fload(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_MIPSMOV_WSTORE or aux_int_to_int32(v_1.aux_int) != off or aux_to_sym(v_1.aux) != sym {
            break
        }
        let val = v_1.args[1]
        if ptr != v_1.args[0] {
            break
        }
        v.reset(OP_MIPSMOV_WGPFP)
        v.add_arg(val)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let x = v_0
        if x.op != OP_MIPSAD_DCONST {
            break
        }
        let off2 = aux_int_to_int32(x.aux_int)
        let ptr = x.args[0]
        let mem = v_1
        if not (is16_bit((off1 + off2) as int64) or x.uses == 1) {
            break
        }
        v.reset(OP_MIPSMOV_FLOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(sym)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP_MIPSMOV_WADDR {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let ptr = v_0.args[0]
        let mem = v_1
        if not can_merge_sym(sym1, sym2) {
            break
        }
        v.reset(OP_MIPSMOV_FLOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_MIPSMOV_FSTORE {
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
    return false
}

//go:linkname rewrite_value_mips_op_mipsmov_fstore cmd/compile/internal/ssa.rewriteValueMIPS_OpMIPSMOVFstore
function rewrite_value_mips_op_mipsmov_fstore(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_MIPSMOV_WGPFP {
            break
        }
        let val = v_1.args[0]
        let mem = v_2
        v.reset(OP_MIPSMOV_WSTORE)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, val, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let x = v_0
        if x.op != OP_MIPSAD_DCONST {
            break
        }
        let off2 = aux_int_to_int32(x.aux_int)
        let ptr = x.args[0]
        let val = v_1
        let mem = v_2
        if not (is16_bit((off1 + off2) as int64) or x.uses == 1) {
            break
        }
        v.reset(OP_MIPSMOV_FSTORE)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, val, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP_MIPSMOV_WADDR {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let ptr = v_0.args[0]
        let val = v_1
        let mem = v_2
        if not can_merge_sym(sym1, sym2) {
            break
        }
        v.reset(OP_MIPSMOV_FSTORE)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg3(ptr, val, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_mips_op_mipsmovh_uload cmd/compile/internal/ssa.rewriteValueMIPS_OpMIPSMOVHUload
function rewrite_value_mips_op_mipsmovh_uload(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let x = v_0
        if x.op != OP_MIPSAD_DCONST {
            break
        }
        let off2 = aux_int_to_int32(x.aux_int)
        let ptr = x.args[0]
        let mem = v_1
        if not (is16_bit((off1 + off2) as int64) or x.uses == 1) {
            break
        }
        v.reset(OP_MIPSMOVH_ULOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(sym)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP_MIPSMOV_WADDR {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let ptr = v_0.args[0]
        let mem = v_1
        if not can_merge_sym(sym1, sym2) {
            break
        }
        v.reset(OP_MIPSMOVH_ULOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_MIPSMOV_HSTORE {
            break
        }
        let off2 = aux_int_to_int32(v_1.aux_int)
        let sym2 = aux_to_sym(v_1.aux)
        let x = v_1.args[1]
        let ptr2 = v_1.args[0]
        if not (sym == sym2 and off == off2 and is_same_ptr(ptr, ptr2)) {
            break
        }
        v.reset(OP_MIPSMOVH_UREG)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_mips_op_mipsmovh_ureg cmd/compile/internal/ssa.rewriteValueMIPS_OpMIPSMOVHUreg
function rewrite_value_mips_op_mipsmovh_ureg(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        if x.op != OP_MIPSMOVB_ULOAD {
            break
        }
        v.reset(OP_MIPSMOV_WREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_MIPSMOVH_ULOAD {
            break
        }
        v.reset(OP_MIPSMOV_WREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_MIPSMOVB_UREG {
            break
        }
        v.reset(OP_MIPSMOV_WREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_MIPSMOVH_UREG {
            break
        }
        v.reset(OP_MIPSMOV_WREG)
        v.add_arg(x)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        if x.op != OP_MIPSMOV_HLOAD {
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
        let mutable v0 = b.new_value0(x.pos, OP_MIPSMOVH_ULOAD, t)
        v.copy_of(v0)
        v0.aux_int = int32_to_aux_int(off)
        v0.aux = sym_to_aux(sym)
        v0.add_arg2(ptr, mem)
        return true
    }
    loop {
        if v_0.op != OP_MIPSAN_DCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_0.args[0]
        v.reset(OP_MIPSAN_DCONST)
        v.aux_int = int32_to_aux_int(c & 0xffff)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_MIPSMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        v.reset(OP_MIPSMOV_WCONST)
        v.aux_int = int32_to_aux_int(c as uint16 as int32)
        return true
    }
    return false
}

//go:linkname rewrite_value_mips_op_mipsmov_hload cmd/compile/internal/ssa.rewriteValueMIPS_OpMIPSMOVHload
function rewrite_value_mips_op_mipsmov_hload(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let x = v_0
        if x.op != OP_MIPSAD_DCONST {
            break
        }
        let off2 = aux_int_to_int32(x.aux_int)
        let ptr = x.args[0]
        let mem = v_1
        if not (is16_bit((off1 + off2) as int64) or x.uses == 1) {
            break
        }
        v.reset(OP_MIPSMOV_HLOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(sym)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP_MIPSMOV_WADDR {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let ptr = v_0.args[0]
        let mem = v_1
        if not can_merge_sym(sym1, sym2) {
            break
        }
        v.reset(OP_MIPSMOV_HLOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_MIPSMOV_HSTORE {
            break
        }
        let off2 = aux_int_to_int32(v_1.aux_int)
        let sym2 = aux_to_sym(v_1.aux)
        let x = v_1.args[1]
        let ptr2 = v_1.args[0]
        if not (sym == sym2 and off == off2 and is_same_ptr(ptr, ptr2)) {
            break
        }
        v.reset(OP_MIPSMOV_HREG)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_mips_op_mipsmov_hreg cmd/compile/internal/ssa.rewriteValueMIPS_OpMIPSMOVHreg
function rewrite_value_mips_op_mipsmov_hreg(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        if x.op != OP_MIPSMOV_BLOAD {
            break
        }
        v.reset(OP_MIPSMOV_WREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_MIPSMOVB_ULOAD {
            break
        }
        v.reset(OP_MIPSMOV_WREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_MIPSMOV_HLOAD {
            break
        }
        v.reset(OP_MIPSMOV_WREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_MIPSMOV_BREG {
            break
        }
        v.reset(OP_MIPSMOV_WREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_MIPSMOVB_UREG {
            break
        }
        v.reset(OP_MIPSMOV_WREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_MIPSMOV_HREG {
            break
        }
        v.reset(OP_MIPSMOV_WREG)
        v.add_arg(x)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        if x.op != OP_MIPSMOVH_ULOAD {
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
        let mutable v0 = b.new_value0(x.pos, OP_MIPSMOV_HLOAD, t)
        v.copy_of(v0)
        v0.aux_int = int32_to_aux_int(off)
        v0.aux = sym_to_aux(sym)
        v0.add_arg2(ptr, mem)
        return true
    }
    loop {
        if v_0.op != OP_MIPSAN_DCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_0.args[0]
        if not (c & 0x8000 == 0) {
            break
        }
        v.reset(OP_MIPSAN_DCONST)
        v.aux_int = int32_to_aux_int(c & 0x7fff)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_MIPSMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        v.reset(OP_MIPSMOV_WCONST)
        v.aux_int = int32_to_aux_int(c as int16 as int32)
        return true
    }
    return false
}

//go:linkname rewrite_value_mips_op_mipsmov_hstore cmd/compile/internal/ssa.rewriteValueMIPS_OpMIPSMOVHstore
function rewrite_value_mips_op_mipsmov_hstore(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let x = v_0
        if x.op != OP_MIPSAD_DCONST {
            break
        }
        let off2 = aux_int_to_int32(x.aux_int)
        let ptr = x.args[0]
        let val = v_1
        let mem = v_2
        if not (is16_bit((off1 + off2) as int64) or x.uses == 1) {
            break
        }
        v.reset(OP_MIPSMOV_HSTORE)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, val, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP_MIPSMOV_WADDR {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let ptr = v_0.args[0]
        let val = v_1
        let mem = v_2
        if not can_merge_sym(sym1, sym2) {
            break
        }
        v.reset(OP_MIPSMOV_HSTORE)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg3(ptr, val, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_MIPSMOV_WCONST or aux_int_to_int32(v_1.aux_int) != 0 {
            break
        }
        let mem = v_2
        v.reset(OP_MIPSMOV_HSTOREZERO)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_MIPSMOV_HREG {
            break
        }
        let x = v_1.args[0]
        let mem = v_2
        v.reset(OP_MIPSMOV_HSTORE)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, x, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_MIPSMOVH_UREG {
            break
        }
        let x = v_1.args[0]
        let mem = v_2
        v.reset(OP_MIPSMOV_HSTORE)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, x, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_MIPSMOV_WREG {
            break
        }
        let x = v_1.args[0]
        let mem = v_2
        v.reset(OP_MIPSMOV_HSTORE)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, x, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_mips_op_mipsmov_hstorezero cmd/compile/internal/ssa.rewriteValueMIPS_OpMIPSMOVHstorezero
function rewrite_value_mips_op_mipsmov_hstorezero(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let x = v_0
        if x.op != OP_MIPSAD_DCONST {
            break
        }
        let off2 = aux_int_to_int32(x.aux_int)
        let ptr = x.args[0]
        let mem = v_1
        if not (is16_bit((off1 + off2) as int64) or x.uses == 1) {
            break
        }
        v.reset(OP_MIPSMOV_HSTOREZERO)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(sym)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP_MIPSMOV_WADDR {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let ptr = v_0.args[0]
        let mem = v_1
        if not can_merge_sym(sym1, sym2) {
            break
        }
        v.reset(OP_MIPSMOV_HSTOREZERO)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg2(ptr, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_mips_op_mipsmov_wload cmd/compile/internal/ssa.rewriteValueMIPS_OpMIPSMOVWload
function rewrite_value_mips_op_mipsmov_wload(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_MIPSMOV_FSTORE or aux_int_to_int32(v_1.aux_int) != off or aux_to_sym(v_1.aux) != sym {
            break
        }
        let val = v_1.args[1]
        if ptr != v_1.args[0] {
            break
        }
        v.reset(OP_MIPSMOV_WFPGP)
        v.add_arg(val)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let x = v_0
        if x.op != OP_MIPSAD_DCONST {
            break
        }
        let off2 = aux_int_to_int32(x.aux_int)
        let ptr = x.args[0]
        let mem = v_1
        if not (is16_bit((off1 + off2) as int64) or x.uses == 1) {
            break
        }
        v.reset(OP_MIPSMOV_WLOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(sym)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP_MIPSMOV_WADDR {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let ptr = v_0.args[0]
        let mem = v_1
        if not can_merge_sym(sym1, sym2) {
            break
        }
        v.reset(OP_MIPSMOV_WLOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_MIPSMOV_WSTORE {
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
    return false
}

//go:linkname rewrite_value_mips_op_mipsmov_wnop cmd/compile/internal/ssa.rewriteValueMIPS_OpMIPSMOVWnop
function rewrite_value_mips_op_mipsmov_wnop(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP_MIPSMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        v.reset(OP_MIPSMOV_WCONST)
        v.aux_int = int32_to_aux_int(c)
        return true
    }
    return false
}

//go:linkname rewrite_value_mips_op_mipsmov_wreg cmd/compile/internal/ssa.rewriteValueMIPS_OpMIPSMOVWreg
function rewrite_value_mips_op_mipsmov_wreg(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if not (x.uses == 1) {
            break
        }
        v.reset(OP_MIPSMOV_WNOP)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_MIPSMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        v.reset(OP_MIPSMOV_WCONST)
        v.aux_int = int32_to_aux_int(c)
        return true
    }
    return false
}

//go:linkname rewrite_value_mips_op_mipsmov_wstore cmd/compile/internal/ssa.rewriteValueMIPS_OpMIPSMOVWstore
function rewrite_value_mips_op_mipsmov_wstore(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_MIPSMOV_WFPGP {
            break
        }
        let val = v_1.args[0]
        let mem = v_2
        v.reset(OP_MIPSMOV_FSTORE)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, val, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let x = v_0
        if x.op != OP_MIPSAD_DCONST {
            break
        }
        let off2 = aux_int_to_int32(x.aux_int)
        let ptr = x.args[0]
        let val = v_1
        let mem = v_2
        if not (is16_bit((off1 + off2) as int64) or x.uses == 1) {
            break
        }
        v.reset(OP_MIPSMOV_WSTORE)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, val, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP_MIPSMOV_WADDR {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let ptr = v_0.args[0]
        let val = v_1
        let mem = v_2
        if not can_merge_sym(sym1, sym2) {
            break
        }
        v.reset(OP_MIPSMOV_WSTORE)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg3(ptr, val, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_MIPSMOV_WCONST or aux_int_to_int32(v_1.aux_int) != 0 {
            break
        }
        let mem = v_2
        v.reset(OP_MIPSMOV_WSTOREZERO)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_MIPSMOV_WREG {
            break
        }
        let x = v_1.args[0]
        let mem = v_2
        v.reset(OP_MIPSMOV_WSTORE)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, x, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_mips_op_mipsmov_wstorezero cmd/compile/internal/ssa.rewriteValueMIPS_OpMIPSMOVWstorezero
function rewrite_value_mips_op_mipsmov_wstorezero(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let x = v_0
        if x.op != OP_MIPSAD_DCONST {
            break
        }
        let off2 = aux_int_to_int32(x.aux_int)
        let ptr = x.args[0]
        let mem = v_1
        if not (is16_bit((off1 + off2) as int64) or x.uses == 1) {
            break
        }
        v.reset(OP_MIPSMOV_WSTOREZERO)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(sym)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP_MIPSMOV_WADDR {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let ptr = v_0.args[0]
        let mem = v_1
        if not can_merge_sym(sym1, sym2) {
            break
        }
        v.reset(OP_MIPSMOV_WSTOREZERO)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg2(ptr, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_mips_op_mipsmul cmd/compile/internal/ssa.rewriteValueMIPS_OpMIPSMUL
function rewrite_value_mips_op_mipsmul(mutable v: &Value) -> boolean {
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                if v_0.op != OP_MIPSMOV_WCONST or aux_int_to_int32(v_0.aux_int) != 0 {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_MIPSMOV_WCONST)
                v.aux_int = int32_to_aux_int(0)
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
                if v_0.op != OP_MIPSMOV_WCONST or aux_int_to_int32(v_0.aux_int) != 1 {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let x = v_1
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
                if v_0.op != OP_MIPSMOV_WCONST or aux_int_to_int32(v_0.aux_int) != -1 {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let x = v_1
                v.reset(OP_MIPSNEG)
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
                if v_0.op != OP_MIPSMOV_WCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int32(v_0.aux_int)
                let x = v_1
                if not is_power_of_two(c as uint32) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_MIPSSL_LCONST)
                v.aux_int = int32_to_aux_int(log32u(c as uint32) as int32)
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
                if v_0.op != OP_MIPSMOV_WCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int32(v_0.aux_int)
                if v_1.op != OP_MIPSMOV_WCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let d = aux_int_to_int32(v_1.aux_int)
                v.reset(OP_MIPSMOV_WCONST)
                v.aux_int = int32_to_aux_int(c * d)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    return false
}

//go:linkname rewrite_value_mips_op_mipsneg cmd/compile/internal/ssa.rewriteValueMIPS_OpMIPSNEG
function rewrite_value_mips_op_mipsneg(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP_MIPSSUB {
            break
        }
        let y = v_0.args[1]
        let x = v_0.args[0]
        v.reset(OP_MIPSSUB)
        v.add_arg2(y, x)
        return true
    }
    loop {
        if v_0.op != OP_MIPSNEG {
            break
        }
        let x = v_0.args[0]
        v.copy_of(x)
        return true
    }
    loop {
        if v_0.op != OP_MIPSMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        v.reset(OP_MIPSMOV_WCONST)
        v.aux_int = int32_to_aux_int(-c)
        return true
    }
    return false
}

//go:linkname rewrite_value_mips_op_mipsor cmd/compile/internal/ssa.rewriteValueMIPS_OpMIPSOR
function rewrite_value_mips_op_mipsor(mutable v: &Value) -> boolean {
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    let mutable b = v.block
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                if v_1.op != OP_MIPSMOV_WCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int32(v_1.aux_int)
                v.reset(OP_MIPSO_RCONST)
                v.aux_int = int32_to_aux_int(c)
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
                if v_0.op != OP_MIPSSGT_UZERO {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let x = v_0.args[0]
                if v_1.op != OP_MIPSSGT_UZERO {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let y = v_1.args[0]
                v.reset(OP_MIPSSGT_UZERO)
                let mutable v0 = b.new_value0(v.pos, OP_MIPSOR, x.type)
                v0.add_arg2(x, y)
                v.add_arg(v0)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    return false
}

//go:linkname rewrite_value_mips_op_mipso_rconst cmd/compile/internal/ssa.rewriteValueMIPS_OpMIPSORconst
function rewrite_value_mips_op_mipso_rconst(mutable v: &Value) -> boolean {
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
        if aux_int_to_int32(v.aux_int) != -1 {
            break
        }
        v.reset(OP_MIPSMOV_WCONST)
        v.aux_int = int32_to_aux_int(-1)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_MIPSMOV_WCONST {
            break
        }
        let d = aux_int_to_int32(v_0.aux_int)
        v.reset(OP_MIPSMOV_WCONST)
        v.aux_int = int32_to_aux_int(c | d)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_MIPSO_RCONST {
            break
        }
        let d = aux_int_to_int32(v_0.aux_int)
        let x = v_0.args[0]
        v.reset(OP_MIPSO_RCONST)
        v.aux_int = int32_to_aux_int(c | d)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_mips_op_mipssgt cmd/compile/internal/ssa.rewriteValueMIPS_OpMIPSSGT
function rewrite_value_mips_op_mipssgt(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP_MIPSMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        v.reset(OP_MIPSSG_TCONST)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_MIPSMOV_WCONST or aux_int_to_int32(v_1.aux_int) != 0 {
            break
        }
        v.reset(OP_MIPSSG_TZERO)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_mips_op_mipssgtu cmd/compile/internal/ssa.rewriteValueMIPS_OpMIPSSGTU
function rewrite_value_mips_op_mipssgtu(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP_MIPSMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        v.reset(OP_MIPSSGT_UCONST)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_MIPSMOV_WCONST or aux_int_to_int32(v_1.aux_int) != 0 {
            break
        }
        v.reset(OP_MIPSSGT_UZERO)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_mips_op_mipssgt_uconst cmd/compile/internal/ssa.rewriteValueMIPS_OpMIPSSGTUconst
function rewrite_value_mips_op_mipssgt_uconst(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_MIPSMOV_WCONST {
            break
        }
        let d = aux_int_to_int32(v_0.aux_int)
        if not (c as uint32 > d as uint32) {
            break
        }
        v.reset(OP_MIPSMOV_WCONST)
        v.aux_int = int32_to_aux_int(1)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_MIPSMOV_WCONST {
            break
        }
        let d = aux_int_to_int32(v_0.aux_int)
        if not (c as uint32 <= d as uint32) {
            break
        }
        v.reset(OP_MIPSMOV_WCONST)
        v.aux_int = int32_to_aux_int(0)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_MIPSMOVB_UREG or not (0xff < c as uint32) {
            break
        }
        v.reset(OP_MIPSMOV_WCONST)
        v.aux_int = int32_to_aux_int(1)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_MIPSMOVH_UREG or not (0xffff < c as uint32) {
            break
        }
        v.reset(OP_MIPSMOV_WCONST)
        v.aux_int = int32_to_aux_int(1)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_MIPSAN_DCONST {
            break
        }
        let m = aux_int_to_int32(v_0.aux_int)
        if not (m as uint32 < c as uint32) {
            break
        }
        v.reset(OP_MIPSMOV_WCONST)
        v.aux_int = int32_to_aux_int(1)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_MIPSSR_LCONST {
            break
        }
        let d = aux_int_to_int32(v_0.aux_int)
        if not (d as uint32 <= 31 and 0xffffffff >> (d as uint32) < c as uint32) {
            break
        }
        v.reset(OP_MIPSMOV_WCONST)
        v.aux_int = int32_to_aux_int(1)
        return true
    }
    return false
}

//go:linkname rewrite_value_mips_op_mipssgt_uzero cmd/compile/internal/ssa.rewriteValueMIPS_OpMIPSSGTUzero
function rewrite_value_mips_op_mipssgt_uzero(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP_MIPSMOV_WCONST {
            break
        }
        let d = aux_int_to_int32(v_0.aux_int)
        if not (d != 0) {
            break
        }
        v.reset(OP_MIPSMOV_WCONST)
        v.aux_int = int32_to_aux_int(1)
        return true
    }
    loop {
        if v_0.op != OP_MIPSMOV_WCONST {
            break
        }
        let d = aux_int_to_int32(v_0.aux_int)
        if not (d == 0) {
            break
        }
        v.reset(OP_MIPSMOV_WCONST)
        v.aux_int = int32_to_aux_int(0)
        return true
    }
    return false
}

//go:linkname rewrite_value_mips_op_mipssg_tconst cmd/compile/internal/ssa.rewriteValueMIPS_OpMIPSSGTconst
function rewrite_value_mips_op_mipssg_tconst(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_MIPSMOV_WCONST {
            break
        }
        let d = aux_int_to_int32(v_0.aux_int)
        if not (c > d) {
            break
        }
        v.reset(OP_MIPSMOV_WCONST)
        v.aux_int = int32_to_aux_int(1)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_MIPSMOV_WCONST {
            break
        }
        let d = aux_int_to_int32(v_0.aux_int)
        if not (c <= d) {
            break
        }
        v.reset(OP_MIPSMOV_WCONST)
        v.aux_int = int32_to_aux_int(0)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_MIPSMOV_BREG or not (0x7f < c) {
            break
        }
        v.reset(OP_MIPSMOV_WCONST)
        v.aux_int = int32_to_aux_int(1)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_MIPSMOV_BREG or not (c <= -0x80) {
            break
        }
        v.reset(OP_MIPSMOV_WCONST)
        v.aux_int = int32_to_aux_int(0)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_MIPSMOVB_UREG or not (0xff < c) {
            break
        }
        v.reset(OP_MIPSMOV_WCONST)
        v.aux_int = int32_to_aux_int(1)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_MIPSMOVB_UREG or not (c < 0) {
            break
        }
        v.reset(OP_MIPSMOV_WCONST)
        v.aux_int = int32_to_aux_int(0)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_MIPSMOV_HREG or not (0x7fff < c) {
            break
        }
        v.reset(OP_MIPSMOV_WCONST)
        v.aux_int = int32_to_aux_int(1)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_MIPSMOV_HREG or not (c <= -0x8000) {
            break
        }
        v.reset(OP_MIPSMOV_WCONST)
        v.aux_int = int32_to_aux_int(0)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_MIPSMOVH_UREG or not (0xffff < c) {
            break
        }
        v.reset(OP_MIPSMOV_WCONST)
        v.aux_int = int32_to_aux_int(1)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_MIPSMOVH_UREG or not (c < 0) {
            break
        }
        v.reset(OP_MIPSMOV_WCONST)
        v.aux_int = int32_to_aux_int(0)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_MIPSAN_DCONST {
            break
        }
        let m = aux_int_to_int32(v_0.aux_int)
        if not (0 <= m and m < c) {
            break
        }
        v.reset(OP_MIPSMOV_WCONST)
        v.aux_int = int32_to_aux_int(1)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_MIPSSR_LCONST {
            break
        }
        let d = aux_int_to_int32(v_0.aux_int)
        if not (0 <= c and d as uint32 <= 31 and 0xffffffff >> (d as uint32) < c as uint32) {
            break
        }
        v.reset(OP_MIPSMOV_WCONST)
        v.aux_int = int32_to_aux_int(1)
        return true
    }
    return false
}

//go:linkname rewrite_value_mips_op_mipssg_tzero cmd/compile/internal/ssa.rewriteValueMIPS_OpMIPSSGTzero
function rewrite_value_mips_op_mipssg_tzero(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP_MIPSMOV_WCONST {
            break
        }
        let d = aux_int_to_int32(v_0.aux_int)
        if not (d > 0) {
            break
        }
        v.reset(OP_MIPSMOV_WCONST)
        v.aux_int = int32_to_aux_int(1)
        return true
    }
    loop {
        if v_0.op != OP_MIPSMOV_WCONST {
            break
        }
        let d = aux_int_to_int32(v_0.aux_int)
        if not (d <= 0) {
            break
        }
        v.reset(OP_MIPSMOV_WCONST)
        v.aux_int = int32_to_aux_int(0)
        return true
    }
    return false
}

//go:linkname rewrite_value_mips_op_mipssll cmd/compile/internal/ssa.rewriteValueMIPS_OpMIPSSLL
function rewrite_value_mips_op_mipssll(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if v_1.op != OP_MIPSMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        v.reset(OP_MIPSSL_LCONST)
        v.aux_int = int32_to_aux_int(c & 31)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_mips_op_mipssl_lconst cmd/compile/internal/ssa.rewriteValueMIPS_OpMIPSSLLconst
function rewrite_value_mips_op_mipssl_lconst(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_MIPSMOV_WCONST {
            break
        }
        let d = aux_int_to_int32(v_0.aux_int)
        v.reset(OP_MIPSMOV_WCONST)
        v.aux_int = int32_to_aux_int(d << (c as uint32))
        return true
    }
    return false
}

//go:linkname rewrite_value_mips_op_mipssra cmd/compile/internal/ssa.rewriteValueMIPS_OpMIPSSRA
function rewrite_value_mips_op_mipssra(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if v_1.op != OP_MIPSMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        v.reset(OP_MIPSSR_ACONST)
        v.aux_int = int32_to_aux_int(c & 31)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_mips_op_mipssr_aconst cmd/compile/internal/ssa.rewriteValueMIPS_OpMIPSSRAconst
function rewrite_value_mips_op_mipssr_aconst(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_MIPSMOV_WCONST {
            break
        }
        let d = aux_int_to_int32(v_0.aux_int)
        v.reset(OP_MIPSMOV_WCONST)
        v.aux_int = int32_to_aux_int(d >> (c as uint32))
        return true
    }
    return false
}

//go:linkname rewrite_value_mips_op_mipssrl cmd/compile/internal/ssa.rewriteValueMIPS_OpMIPSSRL
function rewrite_value_mips_op_mipssrl(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if v_1.op != OP_MIPSMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        v.reset(OP_MIPSSR_LCONST)
        v.aux_int = int32_to_aux_int(c & 31)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_mips_op_mipssr_lconst cmd/compile/internal/ssa.rewriteValueMIPS_OpMIPSSRLconst
function rewrite_value_mips_op_mipssr_lconst(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_MIPSMOV_WCONST {
            break
        }
        let d = aux_int_to_int32(v_0.aux_int)
        v.reset(OP_MIPSMOV_WCONST)
        v.aux_int = int32_to_aux_int(((d as uint32) >> (c as uint32)) as int32)
        return true
    }
    return false
}

//go:linkname rewrite_value_mips_op_mipssub cmd/compile/internal/ssa.rewriteValueMIPS_OpMIPSSUB
function rewrite_value_mips_op_mipssub(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if v_1.op != OP_MIPSMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        v.reset(OP_MIPSSU_BCONST)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_MIPSNEG {
            break
        }
        let y = v_1.args[0]
        v.reset(OP_MIPSADD)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let x = v_0
        if x != v_1 {
            break
        }
        v.reset(OP_MIPSMOV_WCONST)
        v.aux_int = int32_to_aux_int(0)
        return true
    }
    loop {
        if v_0.op != OP_MIPSMOV_WCONST or aux_int_to_int32(v_0.aux_int) != 0 {
            break
        }
        let x = v_1
        v.reset(OP_MIPSNEG)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_mips_op_mipssu_bconst cmd/compile/internal/ssa.rewriteValueMIPS_OpMIPSSUBconst
function rewrite_value_mips_op_mipssu_bconst(mutable v: &Value) -> boolean {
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
        if v_0.op != OP_MIPSMOV_WCONST {
            break
        }
        let d = aux_int_to_int32(v_0.aux_int)
        v.reset(OP_MIPSMOV_WCONST)
        v.aux_int = int32_to_aux_int(d - c)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_MIPSSU_BCONST {
            break
        }
        let d = aux_int_to_int32(v_0.aux_int)
        let x = v_0.args[0]
        v.reset(OP_MIPSAD_DCONST)
        v.aux_int = int32_to_aux_int(-c - d)
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_MIPSAD_DCONST {
            break
        }
        let d = aux_int_to_int32(v_0.aux_int)
        let x = v_0.args[0]
        v.reset(OP_MIPSAD_DCONST)
        v.aux_int = int32_to_aux_int(-c + d)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_mips_op_mipsxor cmd/compile/internal/ssa.rewriteValueMIPS_OpMIPSXOR
function rewrite_value_mips_op_mipsxor(mutable v: &Value) -> boolean {
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                if v_1.op != OP_MIPSMOV_WCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int32(v_1.aux_int)
                v.reset(OP_MIPSXO_RCONST)
                v.aux_int = int32_to_aux_int(c)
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
        v.reset(OP_MIPSMOV_WCONST)
        v.aux_int = int32_to_aux_int(0)
        return true
    }
    return false
}

//go:linkname rewrite_value_mips_op_mipsxo_rconst cmd/compile/internal/ssa.rewriteValueMIPS_OpMIPSXORconst
function rewrite_value_mips_op_mipsxo_rconst(mutable v: &Value) -> boolean {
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
        if v_0.op != OP_MIPSMOV_WCONST {
            break
        }
        let d = aux_int_to_int32(v_0.aux_int)
        v.reset(OP_MIPSMOV_WCONST)
        v.aux_int = int32_to_aux_int(c ^ d)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_MIPSXO_RCONST {
            break
        }
        let d = aux_int_to_int32(v_0.aux_int)
        let x = v_0.args[0]
        v.reset(OP_MIPSXO_RCONST)
        v.aux_int = int32_to_aux_int(c ^ d)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_mips_op_mod16 cmd/compile/internal/ssa.rewriteValueMIPS_OpMod16
function rewrite_value_mips_op_mod16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_SELECT0)
        let mutable v0 = b.new_value0(v.pos, OP_MIPSDIV, types::new_tuple(typ.int32, typ.int32))
        let mutable v1 = b.new_value0(v.pos, OP_SIGN_EXT16TO32, typ.int32)
        v1.add_arg(x)
        let mutable v2 = b.new_value0(v.pos, OP_SIGN_EXT16TO32, typ.int32)
        v2.add_arg(y)
        v0.add_arg2(v1, v2)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_mips_op_mod16u cmd/compile/internal/ssa.rewriteValueMIPS_OpMod16u
function rewrite_value_mips_op_mod16u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_SELECT0)
        let mutable v0 = b.new_value0(v.pos, OP_MIPSDIVU, types::new_tuple(typ.u_int32, typ.u_int32))
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT16TO32, typ.u_int32)
        v1.add_arg(x)
        let mutable v2 = b.new_value0(v.pos, OP_ZERO_EXT16TO32, typ.u_int32)
        v2.add_arg(y)
        v0.add_arg2(v1, v2)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_mips_op_mod32 cmd/compile/internal/ssa.rewriteValueMIPS_OpMod32
function rewrite_value_mips_op_mod32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_SELECT0)
        let mutable v0 = b.new_value0(v.pos, OP_MIPSDIV, types::new_tuple(typ.int32, typ.int32))
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_mips_op_mod32u cmd/compile/internal/ssa.rewriteValueMIPS_OpMod32u
function rewrite_value_mips_op_mod32u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_SELECT0)
        let mutable v0 = b.new_value0(v.pos, OP_MIPSDIVU, types::new_tuple(typ.u_int32, typ.u_int32))
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_mips_op_mod8 cmd/compile/internal/ssa.rewriteValueMIPS_OpMod8
function rewrite_value_mips_op_mod8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_SELECT0)
        let mutable v0 = b.new_value0(v.pos, OP_MIPSDIV, types::new_tuple(typ.int32, typ.int32))
        let mutable v1 = b.new_value0(v.pos, OP_SIGN_EXT8TO32, typ.int32)
        v1.add_arg(x)
        let mutable v2 = b.new_value0(v.pos, OP_SIGN_EXT8TO32, typ.int32)
        v2.add_arg(y)
        v0.add_arg2(v1, v2)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_mips_op_mod8u cmd/compile/internal/ssa.rewriteValueMIPS_OpMod8u
function rewrite_value_mips_op_mod8u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_SELECT0)
        let mutable v0 = b.new_value0(v.pos, OP_MIPSDIVU, types::new_tuple(typ.u_int32, typ.u_int32))
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT8TO32, typ.u_int32)
        v1.add_arg(x)
        let mutable v2 = b.new_value0(v.pos, OP_ZERO_EXT8TO32, typ.u_int32)
        v2.add_arg(y)
        v0.add_arg2(v1, v2)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_mips_op_move cmd/compile/internal/ssa.rewriteValueMIPS_OpMove
function rewrite_value_mips_op_move(mutable v: &Value) -> boolean {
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
        v.reset(OP_MIPSMOV_BSTORE)
        let mutable v0 = b.new_value0(v.pos, OP_MIPSMOVB_ULOAD, typ.u_int8)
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
        v.reset(OP_MIPSMOV_HSTORE)
        let mutable v0 = b.new_value0(v.pos, OP_MIPSMOVH_ULOAD, typ.u_int16)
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
        v.reset(OP_MIPSMOV_BSTORE)
        v.aux_int = int32_to_aux_int(1)
        let mutable v0 = b.new_value0(v.pos, OP_MIPSMOVB_ULOAD, typ.u_int8)
        v0.aux_int = int32_to_aux_int(1)
        v0.add_arg2(src, mem)
        let mutable v1 = b.new_value0(v.pos, OP_MIPSMOV_BSTORE, types::type_mem)
        let mutable v2 = b.new_value0(v.pos, OP_MIPSMOVB_ULOAD, typ.u_int8)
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
        v.reset(OP_MIPSMOV_WSTORE)
        let mutable v0 = b.new_value0(v.pos, OP_MIPSMOV_WLOAD, typ.u_int32)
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
        v.reset(OP_MIPSMOV_HSTORE)
        v.aux_int = int32_to_aux_int(2)
        let mutable v0 = b.new_value0(v.pos, OP_MIPSMOVH_ULOAD, typ.u_int16)
        v0.aux_int = int32_to_aux_int(2)
        v0.add_arg2(src, mem)
        let mutable v1 = b.new_value0(v.pos, OP_MIPSMOV_HSTORE, types::type_mem)
        let mutable v2 = b.new_value0(v.pos, OP_MIPSMOVH_ULOAD, typ.u_int16)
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
        v.reset(OP_MIPSMOV_BSTORE)
        v.aux_int = int32_to_aux_int(3)
        let mutable v0 = b.new_value0(v.pos, OP_MIPSMOVB_ULOAD, typ.u_int8)
        v0.aux_int = int32_to_aux_int(3)
        v0.add_arg2(src, mem)
        let mutable v1 = b.new_value0(v.pos, OP_MIPSMOV_BSTORE, types::type_mem)
        v1.aux_int = int32_to_aux_int(2)
        let mutable v2 = b.new_value0(v.pos, OP_MIPSMOVB_ULOAD, typ.u_int8)
        v2.aux_int = int32_to_aux_int(2)
        v2.add_arg2(src, mem)
        let mutable v3 = b.new_value0(v.pos, OP_MIPSMOV_BSTORE, types::type_mem)
        v3.aux_int = int32_to_aux_int(1)
        let mutable v4 = b.new_value0(v.pos, OP_MIPSMOVB_ULOAD, typ.u_int8)
        v4.aux_int = int32_to_aux_int(1)
        v4.add_arg2(src, mem)
        let mutable v5 = b.new_value0(v.pos, OP_MIPSMOV_BSTORE, types::type_mem)
        let mutable v6 = b.new_value0(v.pos, OP_MIPSMOVB_ULOAD, typ.u_int8)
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
        v.reset(OP_MIPSMOV_BSTORE)
        v.aux_int = int32_to_aux_int(2)
        let mutable v0 = b.new_value0(v.pos, OP_MIPSMOVB_ULOAD, typ.u_int8)
        v0.aux_int = int32_to_aux_int(2)
        v0.add_arg2(src, mem)
        let mutable v1 = b.new_value0(v.pos, OP_MIPSMOV_BSTORE, types::type_mem)
        v1.aux_int = int32_to_aux_int(1)
        let mutable v2 = b.new_value0(v.pos, OP_MIPSMOVB_ULOAD, typ.u_int8)
        v2.aux_int = int32_to_aux_int(1)
        v2.add_arg2(src, mem)
        let mutable v3 = b.new_value0(v.pos, OP_MIPSMOV_BSTORE, types::type_mem)
        let mutable v4 = b.new_value0(v.pos, OP_MIPSMOVB_ULOAD, typ.u_int8)
        v4.add_arg2(src, mem)
        v3.add_arg3(dst, v4, mem)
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
        if not (t.alignment() % 4 == 0) {
            break
        }
        v.reset(OP_MIPSMOV_WSTORE)
        v.aux_int = int32_to_aux_int(4)
        let mutable v0 = b.new_value0(v.pos, OP_MIPSMOV_WLOAD, typ.u_int32)
        v0.aux_int = int32_to_aux_int(4)
        v0.add_arg2(src, mem)
        let mutable v1 = b.new_value0(v.pos, OP_MIPSMOV_WSTORE, types::type_mem)
        let mutable v2 = b.new_value0(v.pos, OP_MIPSMOV_WLOAD, typ.u_int32)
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
        v.reset(OP_MIPSMOV_HSTORE)
        v.aux_int = int32_to_aux_int(6)
        let mutable v0 = b.new_value0(v.pos, OP_MIPSMOV_HLOAD, typ.int16)
        v0.aux_int = int32_to_aux_int(6)
        v0.add_arg2(src, mem)
        let mutable v1 = b.new_value0(v.pos, OP_MIPSMOV_HSTORE, types::type_mem)
        v1.aux_int = int32_to_aux_int(4)
        let mutable v2 = b.new_value0(v.pos, OP_MIPSMOV_HLOAD, typ.int16)
        v2.aux_int = int32_to_aux_int(4)
        v2.add_arg2(src, mem)
        let mutable v3 = b.new_value0(v.pos, OP_MIPSMOV_HSTORE, types::type_mem)
        v3.aux_int = int32_to_aux_int(2)
        let mutable v4 = b.new_value0(v.pos, OP_MIPSMOV_HLOAD, typ.int16)
        v4.aux_int = int32_to_aux_int(2)
        v4.add_arg2(src, mem)
        let mutable v5 = b.new_value0(v.pos, OP_MIPSMOV_HSTORE, types::type_mem)
        let mutable v6 = b.new_value0(v.pos, OP_MIPSMOV_HLOAD, typ.int16)
        v6.add_arg2(src, mem)
        v5.add_arg3(dst, v6, mem)
        v3.add_arg3(dst, v4, v5)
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
        v.reset(OP_MIPSMOV_HSTORE)
        v.aux_int = int32_to_aux_int(4)
        let mutable v0 = b.new_value0(v.pos, OP_MIPSMOV_HLOAD, typ.int16)
        v0.aux_int = int32_to_aux_int(4)
        v0.add_arg2(src, mem)
        let mutable v1 = b.new_value0(v.pos, OP_MIPSMOV_HSTORE, types::type_mem)
        v1.aux_int = int32_to_aux_int(2)
        let mutable v2 = b.new_value0(v.pos, OP_MIPSMOV_HLOAD, typ.int16)
        v2.aux_int = int32_to_aux_int(2)
        v2.add_arg2(src, mem)
        let mutable v3 = b.new_value0(v.pos, OP_MIPSMOV_HSTORE, types::type_mem)
        let mutable v4 = b.new_value0(v.pos, OP_MIPSMOV_HLOAD, typ.int16)
        v4.add_arg2(src, mem)
        v3.add_arg3(dst, v4, mem)
        v1.add_arg3(dst, v2, v3)
        v.add_arg3(dst, v0, v1)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 12 {
            break
        }
        let mutable t = aux_to_type(v.aux)
        let dst = v_0
        let src = v_1
        let mem = v_2
        if not (t.alignment() % 4 == 0) {
            break
        }
        v.reset(OP_MIPSMOV_WSTORE)
        v.aux_int = int32_to_aux_int(8)
        let mutable v0 = b.new_value0(v.pos, OP_MIPSMOV_WLOAD, typ.u_int32)
        v0.aux_int = int32_to_aux_int(8)
        v0.add_arg2(src, mem)
        let mutable v1 = b.new_value0(v.pos, OP_MIPSMOV_WSTORE, types::type_mem)
        v1.aux_int = int32_to_aux_int(4)
        let mutable v2 = b.new_value0(v.pos, OP_MIPSMOV_WLOAD, typ.u_int32)
        v2.aux_int = int32_to_aux_int(4)
        v2.add_arg2(src, mem)
        let mutable v3 = b.new_value0(v.pos, OP_MIPSMOV_WSTORE, types::type_mem)
        let mutable v4 = b.new_value0(v.pos, OP_MIPSMOV_WLOAD, typ.u_int32)
        v4.add_arg2(src, mem)
        v3.add_arg3(dst, v4, mem)
        v1.add_arg3(dst, v2, v3)
        v.add_arg3(dst, v0, v1)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 16 {
            break
        }
        let mutable t = aux_to_type(v.aux)
        let dst = v_0
        let src = v_1
        let mem = v_2
        if not (t.alignment() % 4 == 0) {
            break
        }
        v.reset(OP_MIPSMOV_WSTORE)
        v.aux_int = int32_to_aux_int(12)
        let mutable v0 = b.new_value0(v.pos, OP_MIPSMOV_WLOAD, typ.u_int32)
        v0.aux_int = int32_to_aux_int(12)
        v0.add_arg2(src, mem)
        let mutable v1 = b.new_value0(v.pos, OP_MIPSMOV_WSTORE, types::type_mem)
        v1.aux_int = int32_to_aux_int(8)
        let mutable v2 = b.new_value0(v.pos, OP_MIPSMOV_WLOAD, typ.u_int32)
        v2.aux_int = int32_to_aux_int(8)
        v2.add_arg2(src, mem)
        let mutable v3 = b.new_value0(v.pos, OP_MIPSMOV_WSTORE, types::type_mem)
        v3.aux_int = int32_to_aux_int(4)
        let mutable v4 = b.new_value0(v.pos, OP_MIPSMOV_WLOAD, typ.u_int32)
        v4.aux_int = int32_to_aux_int(4)
        v4.add_arg2(src, mem)
        let mutable v5 = b.new_value0(v.pos, OP_MIPSMOV_WSTORE, types::type_mem)
        let mutable v6 = b.new_value0(v.pos, OP_MIPSMOV_WLOAD, typ.u_int32)
        v6.add_arg2(src, mem)
        v5.add_arg3(dst, v6, mem)
        v3.add_arg3(dst, v4, v5)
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
        if not ((s > 16 and log_large_copy_inner(v, s)) or t.alignment() % 4 != 0) {
            break
        }
        v.reset(OP_MIPS_LOWERED_MOVE)
        v.aux_int = int32_to_aux_int(t.alignment() as int32)
        let mutable v0 = b.new_value0(v.pos, OP_MIPSAD_DCONST, src.type)
        v0.aux_int = int32_to_aux_int((s - move_size(t.alignment(), config)) as int32)
        v0.add_arg(src)
        v.add_arg4(dst, src, v0, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_mips_op_neq16 cmd/compile/internal/ssa.rewriteValueMIPS_OpNeq16
function rewrite_value_mips_op_neq16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_MIPSSGTU)
        let mutable v0 = b.new_value0(v.pos, OP_MIPSXOR, typ.u_int32)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT16TO32, typ.u_int32)
        v1.add_arg(x)
        let mutable v2 = b.new_value0(v.pos, OP_ZERO_EXT16TO32, typ.u_int32)
        v2.add_arg(y)
        v0.add_arg2(v1, v2)
        let mutable v3 = b.new_value0(v.pos, OP_MIPSMOV_WCONST, typ.u_int32)
        v3.aux_int = int32_to_aux_int(0)
        v.add_arg2(v0, v3)
        return true
    }
}

//go:linkname rewrite_value_mips_op_neq32 cmd/compile/internal/ssa.rewriteValueMIPS_OpNeq32
function rewrite_value_mips_op_neq32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_MIPSSGTU)
        let mutable v0 = b.new_value0(v.pos, OP_MIPSXOR, typ.u_int32)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_MIPSMOV_WCONST, typ.u_int32)
        v1.aux_int = int32_to_aux_int(0)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_mips_op_neq32_f cmd/compile/internal/ssa.rewriteValueMIPS_OpNeq32F
function rewrite_value_mips_op_neq32_f(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_MIPSFP_FLAG_FALSE)
        let mutable v0 = b.new_value0(v.pos, OP_MIPSCMPEQF, types::type_flags)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_mips_op_neq64_f cmd/compile/internal/ssa.rewriteValueMIPS_OpNeq64F
function rewrite_value_mips_op_neq64_f(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_MIPSFP_FLAG_FALSE)
        let mutable v0 = b.new_value0(v.pos, OP_MIPSCMPEQD, types::type_flags)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_mips_op_neq8 cmd/compile/internal/ssa.rewriteValueMIPS_OpNeq8
function rewrite_value_mips_op_neq8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_MIPSSGTU)
        let mutable v0 = b.new_value0(v.pos, OP_MIPSXOR, typ.u_int32)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT8TO32, typ.u_int32)
        v1.add_arg(x)
        let mutable v2 = b.new_value0(v.pos, OP_ZERO_EXT8TO32, typ.u_int32)
        v2.add_arg(y)
        v0.add_arg2(v1, v2)
        let mutable v3 = b.new_value0(v.pos, OP_MIPSMOV_WCONST, typ.u_int32)
        v3.aux_int = int32_to_aux_int(0)
        v.add_arg2(v0, v3)
        return true
    }
}

//go:linkname rewrite_value_mips_op_neq_ptr cmd/compile/internal/ssa.rewriteValueMIPS_OpNeqPtr
function rewrite_value_mips_op_neq_ptr(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_MIPSSGTU)
        let mutable v0 = b.new_value0(v.pos, OP_MIPSXOR, typ.u_int32)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_MIPSMOV_WCONST, typ.u_int32)
        v1.aux_int = int32_to_aux_int(0)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_mips_op_not cmd/compile/internal/ssa.rewriteValueMIPS_OpNot
function rewrite_value_mips_op_not(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let x = v_0
        v.reset(OP_MIPSXO_RCONST)
        v.aux_int = int32_to_aux_int(1)
        v.add_arg(x)
        return true
    }
}

//go:linkname rewrite_value_mips_op_off_ptr cmd/compile/internal/ssa.rewriteValueMIPS_OpOffPtr
function rewrite_value_mips_op_off_ptr(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let off = aux_int_to_int64(v.aux_int)
        let ptr = v_0
        if ptr.op != OP_SP {
            break
        }
        v.reset(OP_MIPSMOV_WADDR)
        v.aux_int = int32_to_aux_int(off as int32)
        v.add_arg(ptr)
        return true
    }
    loop {
        let off = aux_int_to_int64(v.aux_int)
        let ptr = v_0
        v.reset(OP_MIPSAD_DCONST)
        v.aux_int = int32_to_aux_int(off as int32)
        v.add_arg(ptr)
        return true
    }
}

//go:linkname rewrite_value_mips_op_rotate_left16 cmd/compile/internal/ssa.rewriteValueMIPS_OpRotateLeft16
function rewrite_value_mips_op_rotate_left16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let x = v_0
        if v_1.op != OP_MIPSMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        v.reset(OP_OR16)
        let mutable v0 = b.new_value0(v.pos, OP_LSH16X32, t)
        let mutable v1 = b.new_value0(v.pos, OP_MIPSMOV_WCONST, typ.u_int32)
        v1.aux_int = int32_to_aux_int(c & 15)
        v0.add_arg2(x, v1)
        let mutable v2 = b.new_value0(v.pos, OP_RSH16_UX32, t)
        let mutable v3 = b.new_value0(v.pos, OP_MIPSMOV_WCONST, typ.u_int32)
        v3.aux_int = int32_to_aux_int(-c & 15)
        v2.add_arg2(x, v3)
        v.add_arg2(v0, v2)
        return true
    }
    return false
}

//go:linkname rewrite_value_mips_op_rotate_left32 cmd/compile/internal/ssa.rewriteValueMIPS_OpRotateLeft32
function rewrite_value_mips_op_rotate_left32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let x = v_0
        if v_1.op != OP_MIPSMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        v.reset(OP_OR32)
        let mutable v0 = b.new_value0(v.pos, OP_LSH32X32, t)
        let mutable v1 = b.new_value0(v.pos, OP_MIPSMOV_WCONST, typ.u_int32)
        v1.aux_int = int32_to_aux_int(c & 31)
        v0.add_arg2(x, v1)
        let mutable v2 = b.new_value0(v.pos, OP_RSH32_UX32, t)
        let mutable v3 = b.new_value0(v.pos, OP_MIPSMOV_WCONST, typ.u_int32)
        v3.aux_int = int32_to_aux_int(-c & 31)
        v2.add_arg2(x, v3)
        v.add_arg2(v0, v2)
        return true
    }
    return false
}

//go:linkname rewrite_value_mips_op_rotate_left64 cmd/compile/internal/ssa.rewriteValueMIPS_OpRotateLeft64
function rewrite_value_mips_op_rotate_left64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let x = v_0
        if v_1.op != OP_MIPSMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        v.reset(OP_OR64)
        let mutable v0 = b.new_value0(v.pos, OP_LSH64X32, t)
        let mutable v1 = b.new_value0(v.pos, OP_MIPSMOV_WCONST, typ.u_int32)
        v1.aux_int = int32_to_aux_int(c & 63)
        v0.add_arg2(x, v1)
        let mutable v2 = b.new_value0(v.pos, OP_RSH64_UX32, t)
        let mutable v3 = b.new_value0(v.pos, OP_MIPSMOV_WCONST, typ.u_int32)
        v3.aux_int = int32_to_aux_int(-c & 63)
        v2.add_arg2(x, v3)
        v.add_arg2(v0, v2)
        return true
    }
    return false
}

//go:linkname rewrite_value_mips_op_rotate_left8 cmd/compile/internal/ssa.rewriteValueMIPS_OpRotateLeft8
function rewrite_value_mips_op_rotate_left8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let x = v_0
        if v_1.op != OP_MIPSMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        v.reset(OP_OR8)
        let mutable v0 = b.new_value0(v.pos, OP_LSH8X32, t)
        let mutable v1 = b.new_value0(v.pos, OP_MIPSMOV_WCONST, typ.u_int32)
        v1.aux_int = int32_to_aux_int(c & 7)
        v0.add_arg2(x, v1)
        let mutable v2 = b.new_value0(v.pos, OP_RSH8_UX32, t)
        let mutable v3 = b.new_value0(v.pos, OP_MIPSMOV_WCONST, typ.u_int32)
        v3.aux_int = int32_to_aux_int(-c & 7)
        v2.add_arg2(x, v3)
        v.add_arg2(v0, v2)
        return true
    }
    return false
}

//go:linkname rewrite_value_mips_op_rsh16_ux16 cmd/compile/internal/ssa.rewriteValueMIPS_OpRsh16Ux16
function rewrite_value_mips_op_rsh16_ux16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_MIPSCMOVZ)
        let mutable v0 = b.new_value0(v.pos, OP_MIPSSRL, t)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT16TO32, typ.u_int32)
        v1.add_arg(x)
        let mutable v2 = b.new_value0(v.pos, OP_ZERO_EXT16TO32, typ.u_int32)
        v2.add_arg(y)
        v0.add_arg2(v1, v2)
        let mutable v3 = b.new_value0(v.pos, OP_MIPSMOV_WCONST, typ.u_int32)
        v3.aux_int = int32_to_aux_int(0)
        let mutable v4 = b.new_value0(v.pos, OP_MIPSSGT_UCONST, typ.bool)
        v4.aux_int = int32_to_aux_int(32)
        v4.add_arg(v2)
        v.add_arg3(v0, v3, v4)
        return true
    }
}

//go:linkname rewrite_value_mips_op_rsh16_ux32 cmd/compile/internal/ssa.rewriteValueMIPS_OpRsh16Ux32
function rewrite_value_mips_op_rsh16_ux32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_MIPSCMOVZ)
        let mutable v0 = b.new_value0(v.pos, OP_MIPSSRL, t)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT16TO32, typ.u_int32)
        v1.add_arg(x)
        v0.add_arg2(v1, y)
        let mutable v2 = b.new_value0(v.pos, OP_MIPSMOV_WCONST, typ.u_int32)
        v2.aux_int = int32_to_aux_int(0)
        let mutable v3 = b.new_value0(v.pos, OP_MIPSSGT_UCONST, typ.bool)
        v3.aux_int = int32_to_aux_int(32)
        v3.add_arg(y)
        v.add_arg3(v0, v2, v3)
        return true
    }
}

//go:linkname rewrite_value_mips_op_rsh16_ux64 cmd/compile/internal/ssa.rewriteValueMIPS_OpRsh16Ux64
function rewrite_value_mips_op_rsh16_ux64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        if v_1.op != OP_CONST64 {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        if not (c as uint32 < 16) {
            break
        }
        v.reset(OP_MIPSSR_LCONST)
        v.aux_int = int32_to_aux_int((c + 16) as int32)
        let mutable v0 = b.new_value0(v.pos, OP_MIPSSL_LCONST, typ.u_int32)
        v0.aux_int = int32_to_aux_int(16)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    loop {
        if v_1.op != OP_CONST64 {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        if not (c as uint32 >= 16) {
            break
        }
        v.reset(OP_MIPSMOV_WCONST)
        v.aux_int = int32_to_aux_int(0)
        return true
    }
    return false
}

//go:linkname rewrite_value_mips_op_rsh16_ux8 cmd/compile/internal/ssa.rewriteValueMIPS_OpRsh16Ux8
function rewrite_value_mips_op_rsh16_ux8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_MIPSCMOVZ)
        let mutable v0 = b.new_value0(v.pos, OP_MIPSSRL, t)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT16TO32, typ.u_int32)
        v1.add_arg(x)
        let mutable v2 = b.new_value0(v.pos, OP_ZERO_EXT8TO32, typ.u_int32)
        v2.add_arg(y)
        v0.add_arg2(v1, v2)
        let mutable v3 = b.new_value0(v.pos, OP_MIPSMOV_WCONST, typ.u_int32)
        v3.aux_int = int32_to_aux_int(0)
        let mutable v4 = b.new_value0(v.pos, OP_MIPSSGT_UCONST, typ.bool)
        v4.aux_int = int32_to_aux_int(32)
        v4.add_arg(v2)
        v.add_arg3(v0, v3, v4)
        return true
    }
}

//go:linkname rewrite_value_mips_op_rsh16x16 cmd/compile/internal/ssa.rewriteValueMIPS_OpRsh16x16
function rewrite_value_mips_op_rsh16x16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_MIPSSRA)
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT16TO32, typ.int32)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_MIPSCMOVZ, typ.u_int32)
        let mutable v2 = b.new_value0(v.pos, OP_ZERO_EXT16TO32, typ.u_int32)
        v2.add_arg(y)
        let mutable v3 = b.new_value0(v.pos, OP_MIPSMOV_WCONST, typ.u_int32)
        v3.aux_int = int32_to_aux_int(31)
        let mutable v4 = b.new_value0(v.pos, OP_MIPSSGT_UCONST, typ.bool)
        v4.aux_int = int32_to_aux_int(32)
        v4.add_arg(v2)
        v1.add_arg3(v2, v3, v4)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_mips_op_rsh16x32 cmd/compile/internal/ssa.rewriteValueMIPS_OpRsh16x32
function rewrite_value_mips_op_rsh16x32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_MIPSSRA)
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT16TO32, typ.int32)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_MIPSCMOVZ, typ.u_int32)
        let mutable v2 = b.new_value0(v.pos, OP_MIPSMOV_WCONST, typ.u_int32)
        v2.aux_int = int32_to_aux_int(31)
        let mutable v3 = b.new_value0(v.pos, OP_MIPSSGT_UCONST, typ.bool)
        v3.aux_int = int32_to_aux_int(32)
        v3.add_arg(y)
        v1.add_arg3(y, v2, v3)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_mips_op_rsh16x64 cmd/compile/internal/ssa.rewriteValueMIPS_OpRsh16x64
function rewrite_value_mips_op_rsh16x64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        if v_1.op != OP_CONST64 {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        if not (c as uint32 < 16) {
            break
        }
        v.reset(OP_MIPSSR_ACONST)
        v.aux_int = int32_to_aux_int((c + 16) as int32)
        let mutable v0 = b.new_value0(v.pos, OP_MIPSSL_LCONST, typ.u_int32)
        v0.aux_int = int32_to_aux_int(16)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_CONST64 {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        if not (c as uint32 >= 16) {
            break
        }
        v.reset(OP_MIPSSR_ACONST)
        v.aux_int = int32_to_aux_int(31)
        let mutable v0 = b.new_value0(v.pos, OP_MIPSSL_LCONST, typ.u_int32)
        v0.aux_int = int32_to_aux_int(16)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    return false
}

//go:linkname rewrite_value_mips_op_rsh16x8 cmd/compile/internal/ssa.rewriteValueMIPS_OpRsh16x8
function rewrite_value_mips_op_rsh16x8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_MIPSSRA)
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT16TO32, typ.int32)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_MIPSCMOVZ, typ.u_int32)
        let mutable v2 = b.new_value0(v.pos, OP_ZERO_EXT8TO32, typ.u_int32)
        v2.add_arg(y)
        let mutable v3 = b.new_value0(v.pos, OP_MIPSMOV_WCONST, typ.u_int32)
        v3.aux_int = int32_to_aux_int(31)
        let mutable v4 = b.new_value0(v.pos, OP_MIPSSGT_UCONST, typ.bool)
        v4.aux_int = int32_to_aux_int(32)
        v4.add_arg(v2)
        v1.add_arg3(v2, v3, v4)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_mips_op_rsh32_ux16 cmd/compile/internal/ssa.rewriteValueMIPS_OpRsh32Ux16
function rewrite_value_mips_op_rsh32_ux16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_MIPSCMOVZ)
        let mutable v0 = b.new_value0(v.pos, OP_MIPSSRL, t)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT16TO32, typ.u_int32)
        v1.add_arg(y)
        v0.add_arg2(x, v1)
        let mutable v2 = b.new_value0(v.pos, OP_MIPSMOV_WCONST, typ.u_int32)
        v2.aux_int = int32_to_aux_int(0)
        let mutable v3 = b.new_value0(v.pos, OP_MIPSSGT_UCONST, typ.bool)
        v3.aux_int = int32_to_aux_int(32)
        v3.add_arg(v1)
        v.add_arg3(v0, v2, v3)
        return true
    }
}

//go:linkname rewrite_value_mips_op_rsh32_ux32 cmd/compile/internal/ssa.rewriteValueMIPS_OpRsh32Ux32
function rewrite_value_mips_op_rsh32_ux32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_MIPSCMOVZ)
        let mutable v0 = b.new_value0(v.pos, OP_MIPSSRL, t)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_MIPSMOV_WCONST, typ.u_int32)
        v1.aux_int = int32_to_aux_int(0)
        let mutable v2 = b.new_value0(v.pos, OP_MIPSSGT_UCONST, typ.bool)
        v2.aux_int = int32_to_aux_int(32)
        v2.add_arg(y)
        v.add_arg3(v0, v1, v2)
        return true
    }
}

//go:linkname rewrite_value_mips_op_rsh32_ux64 cmd/compile/internal/ssa.rewriteValueMIPS_OpRsh32Ux64
function rewrite_value_mips_op_rsh32_ux64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if v_1.op != OP_CONST64 {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        if not (c as uint32 < 32) {
            break
        }
        v.reset(OP_MIPSSR_LCONST)
        v.aux_int = int32_to_aux_int(c as int32)
        v.add_arg(x)
        return true
    }
    loop {
        if v_1.op != OP_CONST64 {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        if not (c as uint32 >= 32) {
            break
        }
        v.reset(OP_MIPSMOV_WCONST)
        v.aux_int = int32_to_aux_int(0)
        return true
    }
    return false
}

//go:linkname rewrite_value_mips_op_rsh32_ux8 cmd/compile/internal/ssa.rewriteValueMIPS_OpRsh32Ux8
function rewrite_value_mips_op_rsh32_ux8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_MIPSCMOVZ)
        let mutable v0 = b.new_value0(v.pos, OP_MIPSSRL, t)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT8TO32, typ.u_int32)
        v1.add_arg(y)
        v0.add_arg2(x, v1)
        let mutable v2 = b.new_value0(v.pos, OP_MIPSMOV_WCONST, typ.u_int32)
        v2.aux_int = int32_to_aux_int(0)
        let mutable v3 = b.new_value0(v.pos, OP_MIPSSGT_UCONST, typ.bool)
        v3.aux_int = int32_to_aux_int(32)
        v3.add_arg(v1)
        v.add_arg3(v0, v2, v3)
        return true
    }
}

//go:linkname rewrite_value_mips_op_rsh32x16 cmd/compile/internal/ssa.rewriteValueMIPS_OpRsh32x16
function rewrite_value_mips_op_rsh32x16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_MIPSSRA)
        let mutable v0 = b.new_value0(v.pos, OP_MIPSCMOVZ, typ.u_int32)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT16TO32, typ.u_int32)
        v1.add_arg(y)
        let mutable v2 = b.new_value0(v.pos, OP_MIPSMOV_WCONST, typ.u_int32)
        v2.aux_int = int32_to_aux_int(31)
        let mutable v3 = b.new_value0(v.pos, OP_MIPSSGT_UCONST, typ.bool)
        v3.aux_int = int32_to_aux_int(32)
        v3.add_arg(v1)
        v0.add_arg3(v1, v2, v3)
        v.add_arg2(x, v0)
        return true
    }
}

//go:linkname rewrite_value_mips_op_rsh32x32 cmd/compile/internal/ssa.rewriteValueMIPS_OpRsh32x32
function rewrite_value_mips_op_rsh32x32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_MIPSSRA)
        let mutable v0 = b.new_value0(v.pos, OP_MIPSCMOVZ, typ.u_int32)
        let mutable v1 = b.new_value0(v.pos, OP_MIPSMOV_WCONST, typ.u_int32)
        v1.aux_int = int32_to_aux_int(31)
        let mutable v2 = b.new_value0(v.pos, OP_MIPSSGT_UCONST, typ.bool)
        v2.aux_int = int32_to_aux_int(32)
        v2.add_arg(y)
        v0.add_arg3(y, v1, v2)
        v.add_arg2(x, v0)
        return true
    }
}

//go:linkname rewrite_value_mips_op_rsh32x64 cmd/compile/internal/ssa.rewriteValueMIPS_OpRsh32x64
function rewrite_value_mips_op_rsh32x64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if v_1.op != OP_CONST64 {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        if not (c as uint32 < 32) {
            break
        }
        v.reset(OP_MIPSSR_ACONST)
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
        if not (c as uint32 >= 32) {
            break
        }
        v.reset(OP_MIPSSR_ACONST)
        v.aux_int = int32_to_aux_int(31)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_mips_op_rsh32x8 cmd/compile/internal/ssa.rewriteValueMIPS_OpRsh32x8
function rewrite_value_mips_op_rsh32x8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_MIPSSRA)
        let mutable v0 = b.new_value0(v.pos, OP_MIPSCMOVZ, typ.u_int32)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT8TO32, typ.u_int32)
        v1.add_arg(y)
        let mutable v2 = b.new_value0(v.pos, OP_MIPSMOV_WCONST, typ.u_int32)
        v2.aux_int = int32_to_aux_int(31)
        let mutable v3 = b.new_value0(v.pos, OP_MIPSSGT_UCONST, typ.bool)
        v3.aux_int = int32_to_aux_int(32)
        v3.add_arg(v1)
        v0.add_arg3(v1, v2, v3)
        v.add_arg2(x, v0)
        return true
    }
}

//go:linkname rewrite_value_mips_op_rsh8_ux16 cmd/compile/internal/ssa.rewriteValueMIPS_OpRsh8Ux16
function rewrite_value_mips_op_rsh8_ux16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_MIPSCMOVZ)
        let mutable v0 = b.new_value0(v.pos, OP_MIPSSRL, t)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT8TO32, typ.u_int32)
        v1.add_arg(x)
        let mutable v2 = b.new_value0(v.pos, OP_ZERO_EXT16TO32, typ.u_int32)
        v2.add_arg(y)
        v0.add_arg2(v1, v2)
        let mutable v3 = b.new_value0(v.pos, OP_MIPSMOV_WCONST, typ.u_int32)
        v3.aux_int = int32_to_aux_int(0)
        let mutable v4 = b.new_value0(v.pos, OP_MIPSSGT_UCONST, typ.bool)
        v4.aux_int = int32_to_aux_int(32)
        v4.add_arg(v2)
        v.add_arg3(v0, v3, v4)
        return true
    }
}

//go:linkname rewrite_value_mips_op_rsh8_ux32 cmd/compile/internal/ssa.rewriteValueMIPS_OpRsh8Ux32
function rewrite_value_mips_op_rsh8_ux32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_MIPSCMOVZ)
        let mutable v0 = b.new_value0(v.pos, OP_MIPSSRL, t)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT8TO32, typ.u_int32)
        v1.add_arg(x)
        v0.add_arg2(v1, y)
        let mutable v2 = b.new_value0(v.pos, OP_MIPSMOV_WCONST, typ.u_int32)
        v2.aux_int = int32_to_aux_int(0)
        let mutable v3 = b.new_value0(v.pos, OP_MIPSSGT_UCONST, typ.bool)
        v3.aux_int = int32_to_aux_int(32)
        v3.add_arg(y)
        v.add_arg3(v0, v2, v3)
        return true
    }
}

//go:linkname rewrite_value_mips_op_rsh8_ux64 cmd/compile/internal/ssa.rewriteValueMIPS_OpRsh8Ux64
function rewrite_value_mips_op_rsh8_ux64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        if v_1.op != OP_CONST64 {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        if not (c as uint32 < 8) {
            break
        }
        v.reset(OP_MIPSSR_LCONST)
        v.aux_int = int32_to_aux_int((c + 24) as int32)
        let mutable v0 = b.new_value0(v.pos, OP_MIPSSL_LCONST, typ.u_int32)
        v0.aux_int = int32_to_aux_int(24)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    loop {
        if v_1.op != OP_CONST64 {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        if not (c as uint32 >= 8) {
            break
        }
        v.reset(OP_MIPSMOV_WCONST)
        v.aux_int = int32_to_aux_int(0)
        return true
    }
    return false
}

//go:linkname rewrite_value_mips_op_rsh8_ux8 cmd/compile/internal/ssa.rewriteValueMIPS_OpRsh8Ux8
function rewrite_value_mips_op_rsh8_ux8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_MIPSCMOVZ)
        let mutable v0 = b.new_value0(v.pos, OP_MIPSSRL, t)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT8TO32, typ.u_int32)
        v1.add_arg(x)
        let mutable v2 = b.new_value0(v.pos, OP_ZERO_EXT8TO32, typ.u_int32)
        v2.add_arg(y)
        v0.add_arg2(v1, v2)
        let mutable v3 = b.new_value0(v.pos, OP_MIPSMOV_WCONST, typ.u_int32)
        v3.aux_int = int32_to_aux_int(0)
        let mutable v4 = b.new_value0(v.pos, OP_MIPSSGT_UCONST, typ.bool)
        v4.aux_int = int32_to_aux_int(32)
        v4.add_arg(v2)
        v.add_arg3(v0, v3, v4)
        return true
    }
}

//go:linkname rewrite_value_mips_op_rsh8x16 cmd/compile/internal/ssa.rewriteValueMIPS_OpRsh8x16
function rewrite_value_mips_op_rsh8x16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_MIPSSRA)
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT16TO32, typ.int32)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_MIPSCMOVZ, typ.u_int32)
        let mutable v2 = b.new_value0(v.pos, OP_ZERO_EXT16TO32, typ.u_int32)
        v2.add_arg(y)
        let mutable v3 = b.new_value0(v.pos, OP_MIPSMOV_WCONST, typ.u_int32)
        v3.aux_int = int32_to_aux_int(31)
        let mutable v4 = b.new_value0(v.pos, OP_MIPSSGT_UCONST, typ.bool)
        v4.aux_int = int32_to_aux_int(32)
        v4.add_arg(v2)
        v1.add_arg3(v2, v3, v4)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_mips_op_rsh8x32 cmd/compile/internal/ssa.rewriteValueMIPS_OpRsh8x32
function rewrite_value_mips_op_rsh8x32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_MIPSSRA)
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT16TO32, typ.int32)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_MIPSCMOVZ, typ.u_int32)
        let mutable v2 = b.new_value0(v.pos, OP_MIPSMOV_WCONST, typ.u_int32)
        v2.aux_int = int32_to_aux_int(31)
        let mutable v3 = b.new_value0(v.pos, OP_MIPSSGT_UCONST, typ.bool)
        v3.aux_int = int32_to_aux_int(32)
        v3.add_arg(y)
        v1.add_arg3(y, v2, v3)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_mips_op_rsh8x64 cmd/compile/internal/ssa.rewriteValueMIPS_OpRsh8x64
function rewrite_value_mips_op_rsh8x64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        if v_1.op != OP_CONST64 {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        if not (c as uint32 < 8) {
            break
        }
        v.reset(OP_MIPSSR_ACONST)
        v.aux_int = int32_to_aux_int((c + 24) as int32)
        let mutable v0 = b.new_value0(v.pos, OP_MIPSSL_LCONST, typ.u_int32)
        v0.aux_int = int32_to_aux_int(24)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_CONST64 {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        if not (c as uint32 >= 8) {
            break
        }
        v.reset(OP_MIPSSR_ACONST)
        v.aux_int = int32_to_aux_int(31)
        let mutable v0 = b.new_value0(v.pos, OP_MIPSSL_LCONST, typ.u_int32)
        v0.aux_int = int32_to_aux_int(24)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    return false
}

//go:linkname rewrite_value_mips_op_rsh8x8 cmd/compile/internal/ssa.rewriteValueMIPS_OpRsh8x8
function rewrite_value_mips_op_rsh8x8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_MIPSSRA)
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT16TO32, typ.int32)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_MIPSCMOVZ, typ.u_int32)
        let mutable v2 = b.new_value0(v.pos, OP_ZERO_EXT8TO32, typ.u_int32)
        v2.add_arg(y)
        let mutable v3 = b.new_value0(v.pos, OP_MIPSMOV_WCONST, typ.u_int32)
        v3.aux_int = int32_to_aux_int(31)
        let mutable v4 = b.new_value0(v.pos, OP_MIPSSGT_UCONST, typ.bool)
        v4.aux_int = int32_to_aux_int(32)
        v4.add_arg(v2)
        v1.add_arg3(v2, v3, v4)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_mips_op_select0 cmd/compile/internal/ssa.rewriteValueMIPS_OpSelect0
function rewrite_value_mips_op_select0(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        if v_0.op != OP_ADD32CARRY {
            break
        }
        let mutable t = v_0.type
        let y = v_0.args[1]
        let x = v_0.args[0]
        v.reset(OP_MIPSADD)
        v.type = t.field_type(0)
        v.add_arg2(x, y)
        return true
    }
    loop {
        if v_0.op != OP_ADD32CARRYWITHCARRY {
            break
        }
        let mutable t = v_0.type
        let c = v_0.args[2]
        let x = v_0.args[0]
        let y = v_0.args[1]
        v.reset(OP_MIPSADD)
        v.type = t.field_type(0)
        let mutable v0 = b.new_value0(v.pos, OP_MIPSADD, t.field_type(0))
        v0.add_arg2(x, y)
        v.add_arg2(c, v0)
        return true
    }
    loop {
        if v_0.op != OP_SUB32CARRY {
            break
        }
        let mutable t = v_0.type
        let y = v_0.args[1]
        let x = v_0.args[0]
        v.reset(OP_MIPSSUB)
        v.type = t.field_type(0)
        v.add_arg2(x, y)
        return true
    }
    loop {
        if v_0.op != OP_MIPSMULTU {
            break
        }
        let mutable v_0_0 = v_0.args[0]
        let mutable v_0_1 = v_0.args[1]
        {
            let mutable i0 = 0
            while i0 <= 1 {
                if v_0_0.op != OP_MIPSMOV_WCONST or aux_int_to_int32(v_0_0.aux_int) != 0 {
                    (i0, v_0_0, v_0_1) = (i0 + 1, v_0_1, v_0_0)
                    continue
                }
                v.reset(OP_MIPSMOV_WCONST)
                v.aux_int = int32_to_aux_int(0)
                return true
                (i0, v_0_0, v_0_1) = (i0 + 1, v_0_1, v_0_0)
            }
        }
        break
    }
    loop {
        if v_0.op != OP_MIPSMULTU {
            break
        }
        let mutable v_0_0 = v_0.args[0]
        let mutable v_0_1 = v_0.args[1]
        {
            let mutable i0 = 0
            while i0 <= 1 {
                if v_0_0.op != OP_MIPSMOV_WCONST or aux_int_to_int32(v_0_0.aux_int) != 1 {
                    (i0, v_0_0, v_0_1) = (i0 + 1, v_0_1, v_0_0)
                    continue
                }
                v.reset(OP_MIPSMOV_WCONST)
                v.aux_int = int32_to_aux_int(0)
                return true
                (i0, v_0_0, v_0_1) = (i0 + 1, v_0_1, v_0_0)
            }
        }
        break
    }
    loop {
        if v_0.op != OP_MIPSMULTU {
            break
        }
        _ = v_0.args[1]
        let mutable v_0_0 = v_0.args[0]
        let mutable v_0_1 = v_0.args[1]
        {
            let mutable i0 = 0
            while i0 <= 1 {
                if v_0_0.op != OP_MIPSMOV_WCONST or aux_int_to_int32(v_0_0.aux_int) != -1 {
                    (i0, v_0_0, v_0_1) = (i0 + 1, v_0_1, v_0_0)
                    continue
                }
                let x = v_0_1
                v.reset(OP_MIPSCMOVZ)
                let mutable v0 = b.new_value0(v.pos, OP_MIPSAD_DCONST, x.type)
                v0.aux_int = int32_to_aux_int(-1)
                v0.add_arg(x)
                let mutable v1 = b.new_value0(v.pos, OP_MIPSMOV_WCONST, typ.u_int32)
                v1.aux_int = int32_to_aux_int(0)
                v.add_arg3(v0, v1, x)
                return true
                (i0, v_0_0, v_0_1) = (i0 + 1, v_0_1, v_0_0)
            }
        }
        break
    }
    loop {
        if v_0.op != OP_MIPSMULTU {
            break
        }
        _ = v_0.args[1]
        let mutable v_0_0 = v_0.args[0]
        let mutable v_0_1 = v_0.args[1]
        {
            let mutable i0 = 0
            while i0 <= 1 {
                if v_0_0.op != OP_MIPSMOV_WCONST {
                    (i0, v_0_0, v_0_1) = (i0 + 1, v_0_1, v_0_0)
                    continue
                }
                let c = aux_int_to_int32(v_0_0.aux_int)
                let x = v_0_1
                if not is_power_of_two(c as uint32) {
                    (i0, v_0_0, v_0_1) = (i0 + 1, v_0_1, v_0_0)
                    continue
                }
                v.reset(OP_MIPSSR_LCONST)
                v.aux_int = int32_to_aux_int((32 - log32u(c as uint32)) as int32)
                v.add_arg(x)
                return true
                (i0, v_0_0, v_0_1) = (i0 + 1, v_0_1, v_0_0)
            }
        }
        break
    }
    loop {
        if v_0.op != OP_MIPSMULTU {
            break
        }
        _ = v_0.args[1]
        let mutable v_0_0 = v_0.args[0]
        let mutable v_0_1 = v_0.args[1]
        {
            let mutable i0 = 0
            while i0 <= 1 {
                if v_0_0.op != OP_MIPSMOV_WCONST {
                    (i0, v_0_0, v_0_1) = (i0 + 1, v_0_1, v_0_0)
                    continue
                }
                let c = aux_int_to_int32(v_0_0.aux_int)
                if v_0_1.op != OP_MIPSMOV_WCONST {
                    (i0, v_0_0, v_0_1) = (i0 + 1, v_0_1, v_0_0)
                    continue
                }
                let d = aux_int_to_int32(v_0_1.aux_int)
                v.reset(OP_MIPSMOV_WCONST)
                v.aux_int = int32_to_aux_int((((c as uint32 as int64) * (d as uint32 as int64)) >> 32) as int32)
                return true
                (i0, v_0_0, v_0_1) = (i0 + 1, v_0_1, v_0_0)
            }
        }
        break
    }
    loop {
        if v_0.op != OP_MIPSDIV {
            break
        }
        _ = v_0.args[1]
        let v_0_0 = v_0.args[0]
        if v_0_0.op != OP_MIPSMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0_0.aux_int)
        let v_0_1 = v_0.args[1]
        if v_0_1.op != OP_MIPSMOV_WCONST {
            break
        }
        let d = aux_int_to_int32(v_0_1.aux_int)
        if not (d != 0) {
            break
        }
        v.reset(OP_MIPSMOV_WCONST)
        v.aux_int = int32_to_aux_int(c % d)
        return true
    }
    loop {
        if v_0.op != OP_MIPSDIVU {
            break
        }
        _ = v_0.args[1]
        let v_0_0 = v_0.args[0]
        if v_0_0.op != OP_MIPSMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0_0.aux_int)
        let v_0_1 = v_0.args[1]
        if v_0_1.op != OP_MIPSMOV_WCONST {
            break
        }
        let d = aux_int_to_int32(v_0_1.aux_int)
        if not (d != 0) {
            break
        }
        v.reset(OP_MIPSMOV_WCONST)
        v.aux_int = int32_to_aux_int(((c as uint32) % (d as uint32)) as int32)
        return true
    }
    return false
}

//go:linkname rewrite_value_mips_op_select1 cmd/compile/internal/ssa.rewriteValueMIPS_OpSelect1
function rewrite_value_mips_op_select1(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        if v_0.op != OP_ADD32CARRY {
            break
        }
        let mutable t = v_0.type
        let y = v_0.args[1]
        let x = v_0.args[0]
        v.reset(OP_MIPSSGTU)
        v.type = typ.bool
        let mutable v0 = b.new_value0(v.pos, OP_MIPSADD, t.field_type(0))
        v0.add_arg2(x, y)
        v.add_arg2(x, v0)
        return true
    }
    loop {
        if v_0.op != OP_ADD32CARRYWITHCARRY {
            break
        }
        let mutable t = v_0.type
        let c = v_0.args[2]
        let x = v_0.args[0]
        let y = v_0.args[1]
        v.reset(OP_MIPSOR)
        v.type = typ.bool
        let mutable v0 = b.new_value0(v.pos, OP_MIPSSGTU, typ.bool)
        let mutable xy = b.new_value0(v.pos, OP_MIPSADD, t.field_type(0))
        xy.add_arg2(x, y)
        v0.add_arg2(x, xy)
        let mutable v2 = b.new_value0(v.pos, OP_MIPSSGTU, typ.bool)
        let mutable v3 = b.new_value0(v.pos, OP_MIPSADD, t.field_type(0))
        v3.add_arg2(c, xy)
        v2.add_arg2(xy, v3)
        v.add_arg2(v0, v2)
        return true
    }
    loop {
        if v_0.op != OP_SUB32CARRY {
            break
        }
        let mutable t = v_0.type
        let y = v_0.args[1]
        let x = v_0.args[0]
        v.reset(OP_MIPSSGTU)
        v.type = typ.bool
        let mutable v0 = b.new_value0(v.pos, OP_MIPSSUB, t.field_type(0))
        v0.add_arg2(x, y)
        v.add_arg2(v0, x)
        return true
    }
    loop {
        if v_0.op != OP_MIPSMULTU {
            break
        }
        let mutable v_0_0 = v_0.args[0]
        let mutable v_0_1 = v_0.args[1]
        {
            let mutable i0 = 0
            while i0 <= 1 {
                if v_0_0.op != OP_MIPSMOV_WCONST or aux_int_to_int32(v_0_0.aux_int) != 0 {
                    (i0, v_0_0, v_0_1) = (i0 + 1, v_0_1, v_0_0)
                    continue
                }
                v.reset(OP_MIPSMOV_WCONST)
                v.aux_int = int32_to_aux_int(0)
                return true
                (i0, v_0_0, v_0_1) = (i0 + 1, v_0_1, v_0_0)
            }
        }
        break
    }
    loop {
        if v_0.op != OP_MIPSMULTU {
            break
        }
        _ = v_0.args[1]
        let mutable v_0_0 = v_0.args[0]
        let mutable v_0_1 = v_0.args[1]
        {
            let mutable i0 = 0
            while i0 <= 1 {
                if v_0_0.op != OP_MIPSMOV_WCONST or aux_int_to_int32(v_0_0.aux_int) != 1 {
                    (i0, v_0_0, v_0_1) = (i0 + 1, v_0_1, v_0_0)
                    continue
                }
                let x = v_0_1
                v.copy_of(x)
                return true
                (i0, v_0_0, v_0_1) = (i0 + 1, v_0_1, v_0_0)
            }
        }
        break
    }
    loop {
        if v_0.op != OP_MIPSMULTU {
            break
        }
        _ = v_0.args[1]
        let mutable v_0_0 = v_0.args[0]
        let mutable v_0_1 = v_0.args[1]
        {
            let mutable i0 = 0
            while i0 <= 1 {
                if v_0_0.op != OP_MIPSMOV_WCONST or aux_int_to_int32(v_0_0.aux_int) != -1 {
                    (i0, v_0_0, v_0_1) = (i0 + 1, v_0_1, v_0_0)
                    continue
                }
                let x = v_0_1
                v.reset(OP_MIPSNEG)
                v.type = x.type
                v.add_arg(x)
                return true
                (i0, v_0_0, v_0_1) = (i0 + 1, v_0_1, v_0_0)
            }
        }
        break
    }
    loop {
        if v_0.op != OP_MIPSMULTU {
            break
        }
        _ = v_0.args[1]
        let mutable v_0_0 = v_0.args[0]
        let mutable v_0_1 = v_0.args[1]
        {
            let mutable i0 = 0
            while i0 <= 1 {
                if v_0_0.op != OP_MIPSMOV_WCONST {
                    (i0, v_0_0, v_0_1) = (i0 + 1, v_0_1, v_0_0)
                    continue
                }
                let c = aux_int_to_int32(v_0_0.aux_int)
                let x = v_0_1
                if not is_power_of_two(c as uint32) {
                    (i0, v_0_0, v_0_1) = (i0 + 1, v_0_1, v_0_0)
                    continue
                }
                v.reset(OP_MIPSSL_LCONST)
                v.aux_int = int32_to_aux_int(log32u(c as uint32) as int32)
                v.add_arg(x)
                return true
                (i0, v_0_0, v_0_1) = (i0 + 1, v_0_1, v_0_0)
            }
        }
        break
    }
    loop {
        if v_0.op != OP_MIPSMULTU {
            break
        }
        _ = v_0.args[1]
        let mutable v_0_0 = v_0.args[0]
        let mutable v_0_1 = v_0.args[1]
        {
            let mutable i0 = 0
            while i0 <= 1 {
                if v_0_0.op != OP_MIPSMOV_WCONST {
                    (i0, v_0_0, v_0_1) = (i0 + 1, v_0_1, v_0_0)
                    continue
                }
                let c = aux_int_to_int32(v_0_0.aux_int)
                if v_0_1.op != OP_MIPSMOV_WCONST {
                    (i0, v_0_0, v_0_1) = (i0 + 1, v_0_1, v_0_0)
                    continue
                }
                let d = aux_int_to_int32(v_0_1.aux_int)
                v.reset(OP_MIPSMOV_WCONST)
                v.aux_int = int32_to_aux_int(((c as uint32) * (d as uint32)) as int32)
                return true
                (i0, v_0_0, v_0_1) = (i0 + 1, v_0_1, v_0_0)
            }
        }
        break
    }
    loop {
        if v_0.op != OP_MIPSDIV {
            break
        }
        _ = v_0.args[1]
        let v_0_0 = v_0.args[0]
        if v_0_0.op != OP_MIPSMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0_0.aux_int)
        let v_0_1 = v_0.args[1]
        if v_0_1.op != OP_MIPSMOV_WCONST {
            break
        }
        let d = aux_int_to_int32(v_0_1.aux_int)
        if not (d != 0) {
            break
        }
        v.reset(OP_MIPSMOV_WCONST)
        v.aux_int = int32_to_aux_int(c / d)
        return true
    }
    loop {
        if v_0.op != OP_MIPSDIVU {
            break
        }
        _ = v_0.args[1]
        let v_0_0 = v_0.args[0]
        if v_0_0.op != OP_MIPSMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0_0.aux_int)
        let v_0_1 = v_0.args[1]
        if v_0_1.op != OP_MIPSMOV_WCONST {
            break
        }
        let d = aux_int_to_int32(v_0_1.aux_int)
        if not (d != 0) {
            break
        }
        v.reset(OP_MIPSMOV_WCONST)
        v.aux_int = int32_to_aux_int(((c as uint32) / (d as uint32)) as int32)
        return true
    }
    return false
}

//go:linkname rewrite_value_mips_op_signmask cmd/compile/internal/ssa.rewriteValueMIPS_OpSignmask
function rewrite_value_mips_op_signmask(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let x = v_0
        v.reset(OP_MIPSSR_ACONST)
        v.aux_int = int32_to_aux_int(31)
        v.add_arg(x)
        return true
    }
}

//go:linkname rewrite_value_mips_op_slicemask cmd/compile/internal/ssa.rewriteValueMIPS_OpSlicemask
function rewrite_value_mips_op_slicemask(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let t = v.type
        let x = v_0
        v.reset(OP_MIPSSR_ACONST)
        v.aux_int = int32_to_aux_int(31)
        let mutable v0 = b.new_value0(v.pos, OP_MIPSNEG, t)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_mips_op_store cmd/compile/internal/ssa.rewriteValueMIPS_OpStore
function rewrite_value_mips_op_store(mutable v: &Value) -> boolean {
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
        v.reset(OP_MIPSMOV_BSTORE)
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
        v.reset(OP_MIPSMOV_HSTORE)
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
        v.reset(OP_MIPSMOV_WSTORE)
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
        v.reset(OP_MIPSMOV_FSTORE)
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
        v.reset(OP_MIPSMOV_DSTORE)
        v.add_arg3(ptr, val, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_mips_op_sub32withcarry cmd/compile/internal/ssa.rewriteValueMIPS_OpSub32withcarry
function rewrite_value_mips_op_sub32withcarry(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        let c = v_2
        v.reset(OP_MIPSSUB)
        let mutable v0 = b.new_value0(v.pos, OP_MIPSSUB, t)
        v0.add_arg2(x, y)
        v.add_arg2(v0, c)
        return true
    }
}

//go:linkname rewrite_value_mips_op_zero cmd/compile/internal/ssa.rewriteValueMIPS_OpZero
function rewrite_value_mips_op_zero(mutable v: &Value) -> boolean {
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
        v.reset(OP_MIPSMOV_BSTORE)
        let mutable v0 = b.new_value0(v.pos, OP_MIPSMOV_WCONST, typ.u_int32)
        v0.aux_int = int32_to_aux_int(0)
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
        v.reset(OP_MIPSMOV_HSTORE)
        let mutable v0 = b.new_value0(v.pos, OP_MIPSMOV_WCONST, typ.u_int32)
        v0.aux_int = int32_to_aux_int(0)
        v.add_arg3(ptr, v0, mem)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 2 {
            break
        }
        let ptr = v_0
        let mem = v_1
        v.reset(OP_MIPSMOV_BSTORE)
        v.aux_int = int32_to_aux_int(1)
        let mutable v0 = b.new_value0(v.pos, OP_MIPSMOV_WCONST, typ.u_int32)
        v0.aux_int = int32_to_aux_int(0)
        let mutable v1 = b.new_value0(v.pos, OP_MIPSMOV_BSTORE, types::type_mem)
        v1.aux_int = int32_to_aux_int(0)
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
        v.reset(OP_MIPSMOV_WSTORE)
        let mutable v0 = b.new_value0(v.pos, OP_MIPSMOV_WCONST, typ.u_int32)
        v0.aux_int = int32_to_aux_int(0)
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
        v.reset(OP_MIPSMOV_HSTORE)
        v.aux_int = int32_to_aux_int(2)
        let mutable v0 = b.new_value0(v.pos, OP_MIPSMOV_WCONST, typ.u_int32)
        v0.aux_int = int32_to_aux_int(0)
        let mutable v1 = b.new_value0(v.pos, OP_MIPSMOV_HSTORE, types::type_mem)
        v1.aux_int = int32_to_aux_int(0)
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
        v.reset(OP_MIPSMOV_BSTORE)
        v.aux_int = int32_to_aux_int(3)
        let mutable v0 = b.new_value0(v.pos, OP_MIPSMOV_WCONST, typ.u_int32)
        v0.aux_int = int32_to_aux_int(0)
        let mutable v1 = b.new_value0(v.pos, OP_MIPSMOV_BSTORE, types::type_mem)
        v1.aux_int = int32_to_aux_int(2)
        let mutable v2 = b.new_value0(v.pos, OP_MIPSMOV_BSTORE, types::type_mem)
        v2.aux_int = int32_to_aux_int(1)
        let mutable v3 = b.new_value0(v.pos, OP_MIPSMOV_BSTORE, types::type_mem)
        v3.aux_int = int32_to_aux_int(0)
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
        v.reset(OP_MIPSMOV_BSTORE)
        v.aux_int = int32_to_aux_int(2)
        let mutable v0 = b.new_value0(v.pos, OP_MIPSMOV_WCONST, typ.u_int32)
        v0.aux_int = int32_to_aux_int(0)
        let mutable v1 = b.new_value0(v.pos, OP_MIPSMOV_BSTORE, types::type_mem)
        v1.aux_int = int32_to_aux_int(1)
        let mutable v2 = b.new_value0(v.pos, OP_MIPSMOV_BSTORE, types::type_mem)
        v2.aux_int = int32_to_aux_int(0)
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
        v.reset(OP_MIPSMOV_HSTORE)
        v.aux_int = int32_to_aux_int(4)
        let mutable v0 = b.new_value0(v.pos, OP_MIPSMOV_WCONST, typ.u_int32)
        v0.aux_int = int32_to_aux_int(0)
        let mutable v1 = b.new_value0(v.pos, OP_MIPSMOV_HSTORE, types::type_mem)
        v1.aux_int = int32_to_aux_int(2)
        let mutable v2 = b.new_value0(v.pos, OP_MIPSMOV_HSTORE, types::type_mem)
        v2.aux_int = int32_to_aux_int(0)
        v2.add_arg3(ptr, v0, mem)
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
        if not (t.alignment() % 4 == 0) {
            break
        }
        v.reset(OP_MIPSMOV_WSTORE)
        v.aux_int = int32_to_aux_int(4)
        let mutable v0 = b.new_value0(v.pos, OP_MIPSMOV_WCONST, typ.u_int32)
        v0.aux_int = int32_to_aux_int(0)
        let mutable v1 = b.new_value0(v.pos, OP_MIPSMOV_WSTORE, types::type_mem)
        v1.aux_int = int32_to_aux_int(0)
        v1.add_arg3(ptr, v0, mem)
        v.add_arg3(ptr, v0, v1)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 12 {
            break
        }
        let mutable t = aux_to_type(v.aux)
        let ptr = v_0
        let mem = v_1
        if not (t.alignment() % 4 == 0) {
            break
        }
        v.reset(OP_MIPSMOV_WSTORE)
        v.aux_int = int32_to_aux_int(8)
        let mutable v0 = b.new_value0(v.pos, OP_MIPSMOV_WCONST, typ.u_int32)
        v0.aux_int = int32_to_aux_int(0)
        let mutable v1 = b.new_value0(v.pos, OP_MIPSMOV_WSTORE, types::type_mem)
        v1.aux_int = int32_to_aux_int(4)
        let mutable v2 = b.new_value0(v.pos, OP_MIPSMOV_WSTORE, types::type_mem)
        v2.aux_int = int32_to_aux_int(0)
        v2.add_arg3(ptr, v0, mem)
        v1.add_arg3(ptr, v0, v2)
        v.add_arg3(ptr, v0, v1)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 16 {
            break
        }
        let mutable t = aux_to_type(v.aux)
        let ptr = v_0
        let mem = v_1
        if not (t.alignment() % 4 == 0) {
            break
        }
        v.reset(OP_MIPSMOV_WSTORE)
        v.aux_int = int32_to_aux_int(12)
        let mutable v0 = b.new_value0(v.pos, OP_MIPSMOV_WCONST, typ.u_int32)
        v0.aux_int = int32_to_aux_int(0)
        let mutable v1 = b.new_value0(v.pos, OP_MIPSMOV_WSTORE, types::type_mem)
        v1.aux_int = int32_to_aux_int(8)
        let mutable v2 = b.new_value0(v.pos, OP_MIPSMOV_WSTORE, types::type_mem)
        v2.aux_int = int32_to_aux_int(4)
        let mutable v3 = b.new_value0(v.pos, OP_MIPSMOV_WSTORE, types::type_mem)
        v3.aux_int = int32_to_aux_int(0)
        v3.add_arg3(ptr, v0, mem)
        v2.add_arg3(ptr, v0, v3)
        v1.add_arg3(ptr, v0, v2)
        v.add_arg3(ptr, v0, v1)
        return true
    }
    loop {
        let s = aux_int_to_int64(v.aux_int)
        let mutable t = aux_to_type(v.aux)
        let ptr = v_0
        let mem = v_1
        if not (s > 16 or t.alignment() % 4 != 0) {
            break
        }
        v.reset(OP_MIPS_LOWERED_ZERO)
        v.aux_int = int32_to_aux_int(t.alignment() as int32)
        let mutable v0 = b.new_value0(v.pos, OP_MIPSAD_DCONST, ptr.type)
        v0.aux_int = int32_to_aux_int((s - move_size(t.alignment(), config)) as int32)
        v0.add_arg(ptr)
        v.add_arg3(ptr, v0, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_mips_op_zeromask cmd/compile/internal/ssa.rewriteValueMIPS_OpZeromask
function rewrite_value_mips_op_zeromask(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        v.reset(OP_MIPSNEG)
        let mutable v0 = b.new_value0(v.pos, OP_MIPSSGTU, typ.bool)
        let mutable v1 = b.new_value0(v.pos, OP_MIPSMOV_WCONST, typ.u_int32)
        v1.aux_int = int32_to_aux_int(0)
        v0.add_arg2(x, v1)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_block_mips cmd/compile/internal/ssa.rewriteBlockMIPS
function rewrite_block_mips(mutable b: &Block) -> boolean {
    when b.kind is {
        BLOCK_MIPSEQ => {
            while b.controls[0].op == OP_MIPSFP_FLAG_TRUE {
                let v_0 = b.controls[0]
                let cmp = v_0.args[0]
                b.reset_with_control(BLOCK_MIPSFPF, cmp)
                return true
            }
            while b.controls[0].op == OP_MIPSFP_FLAG_FALSE {
                let v_0 = b.controls[0]
                let cmp = v_0.args[0]
                b.reset_with_control(BLOCK_MIPSFPT, cmp)
                return true
            }
            while b.controls[0].op == OP_MIPSXO_RCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 1 {
                    break
                }
                let cmp = v_0.args[0]
                if cmp.op != OP_MIPSSGT {
                    break
                }
                b.reset_with_control(BLOCK_MIPSNE, cmp)
                return true
            }
            while b.controls[0].op == OP_MIPSXO_RCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 1 {
                    break
                }
                let cmp = v_0.args[0]
                if cmp.op != OP_MIPSSGTU {
                    break
                }
                b.reset_with_control(BLOCK_MIPSNE, cmp)
                return true
            }
            while b.controls[0].op == OP_MIPSXO_RCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 1 {
                    break
                }
                let cmp = v_0.args[0]
                if cmp.op != OP_MIPSSG_TCONST {
                    break
                }
                b.reset_with_control(BLOCK_MIPSNE, cmp)
                return true
            }
            while b.controls[0].op == OP_MIPSXO_RCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 1 {
                    break
                }
                let cmp = v_0.args[0]
                if cmp.op != OP_MIPSSGT_UCONST {
                    break
                }
                b.reset_with_control(BLOCK_MIPSNE, cmp)
                return true
            }
            while b.controls[0].op == OP_MIPSXO_RCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 1 {
                    break
                }
                let cmp = v_0.args[0]
                if cmp.op != OP_MIPSSG_TZERO {
                    break
                }
                b.reset_with_control(BLOCK_MIPSNE, cmp)
                return true
            }
            while b.controls[0].op == OP_MIPSXO_RCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 1 {
                    break
                }
                let cmp = v_0.args[0]
                if cmp.op != OP_MIPSSGT_UZERO {
                    break
                }
                b.reset_with_control(BLOCK_MIPSNE, cmp)
                return true
            }
            while b.controls[0].op == OP_MIPSSGT_UCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 1 {
                    break
                }
                let x = v_0.args[0]
                b.reset_with_control(BLOCK_MIPSNE, x)
                return true
            }
            while b.controls[0].op == OP_MIPSSGT_UZERO {
                let v_0 = b.controls[0]
                let x = v_0.args[0]
                b.reset_with_control(BLOCK_MIPSEQ, x)
                return true
            }
            while b.controls[0].op == OP_MIPSSG_TCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let x = v_0.args[0]
                b.reset_with_control(BLOCK_MIPSGEZ, x)
                return true
            }
            while b.controls[0].op == OP_MIPSSG_TZERO {
                let v_0 = b.controls[0]
                let x = v_0.args[0]
                b.reset_with_control(BLOCK_MIPSLEZ, x)
                return true
            }
            while b.controls[0].op == OP_MIPSMOV_WCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                b.reset(BLOCK_FIRST)
                return true
            }
            while b.controls[0].op == OP_MIPSMOV_WCONST {
                let v_0 = b.controls[0]
                let c = aux_int_to_int32(v_0.aux_int)
                if not (c != 0) {
                    break
                }
                b.reset(BLOCK_FIRST)
                b.swap_successors()
                return true
            }
        }
        BLOCK_MIPSGEZ => {
            while b.controls[0].op == OP_MIPSMOV_WCONST {
                let v_0 = b.controls[0]
                let c = aux_int_to_int32(v_0.aux_int)
                if not (c >= 0) {
                    break
                }
                b.reset(BLOCK_FIRST)
                return true
            }
            while b.controls[0].op == OP_MIPSMOV_WCONST {
                let v_0 = b.controls[0]
                let c = aux_int_to_int32(v_0.aux_int)
                if not (c < 0) {
                    break
                }
                b.reset(BLOCK_FIRST)
                b.swap_successors()
                return true
            }
        }
        BLOCK_MIPSGTZ => {
            while b.controls[0].op == OP_MIPSMOV_WCONST {
                let v_0 = b.controls[0]
                let c = aux_int_to_int32(v_0.aux_int)
                if not (c > 0) {
                    break
                }
                b.reset(BLOCK_FIRST)
                return true
            }
            while b.controls[0].op == OP_MIPSMOV_WCONST {
                let v_0 = b.controls[0]
                let c = aux_int_to_int32(v_0.aux_int)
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
                b.reset_with_control(BLOCK_MIPSNE, cond)
                return true
            }
        }
        BLOCK_MIPSLEZ => {
            while b.controls[0].op == OP_MIPSMOV_WCONST {
                let v_0 = b.controls[0]
                let c = aux_int_to_int32(v_0.aux_int)
                if not (c <= 0) {
                    break
                }
                b.reset(BLOCK_FIRST)
                return true
            }
            while b.controls[0].op == OP_MIPSMOV_WCONST {
                let v_0 = b.controls[0]
                let c = aux_int_to_int32(v_0.aux_int)
                if not (c > 0) {
                    break
                }
                b.reset(BLOCK_FIRST)
                b.swap_successors()
                return true
            }
        }
        BLOCK_MIPSLTZ => {
            while b.controls[0].op == OP_MIPSMOV_WCONST {
                let v_0 = b.controls[0]
                let c = aux_int_to_int32(v_0.aux_int)
                if not (c < 0) {
                    break
                }
                b.reset(BLOCK_FIRST)
                return true
            }
            while b.controls[0].op == OP_MIPSMOV_WCONST {
                let v_0 = b.controls[0]
                let c = aux_int_to_int32(v_0.aux_int)
                if not (c >= 0) {
                    break
                }
                b.reset(BLOCK_FIRST)
                b.swap_successors()
                return true
            }
        }
        BLOCK_MIPSNE => {
            while b.controls[0].op == OP_MIPSFP_FLAG_TRUE {
                let v_0 = b.controls[0]
                let cmp = v_0.args[0]
                b.reset_with_control(BLOCK_MIPSFPT, cmp)
                return true
            }
            while b.controls[0].op == OP_MIPSFP_FLAG_FALSE {
                let v_0 = b.controls[0]
                let cmp = v_0.args[0]
                b.reset_with_control(BLOCK_MIPSFPF, cmp)
                return true
            }
            while b.controls[0].op == OP_MIPSXO_RCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 1 {
                    break
                }
                let cmp = v_0.args[0]
                if cmp.op != OP_MIPSSGT {
                    break
                }
                b.reset_with_control(BLOCK_MIPSEQ, cmp)
                return true
            }
            while b.controls[0].op == OP_MIPSXO_RCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 1 {
                    break
                }
                let cmp = v_0.args[0]
                if cmp.op != OP_MIPSSGTU {
                    break
                }
                b.reset_with_control(BLOCK_MIPSEQ, cmp)
                return true
            }
            while b.controls[0].op == OP_MIPSXO_RCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 1 {
                    break
                }
                let cmp = v_0.args[0]
                if cmp.op != OP_MIPSSG_TCONST {
                    break
                }
                b.reset_with_control(BLOCK_MIPSEQ, cmp)
                return true
            }
            while b.controls[0].op == OP_MIPSXO_RCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 1 {
                    break
                }
                let cmp = v_0.args[0]
                if cmp.op != OP_MIPSSGT_UCONST {
                    break
                }
                b.reset_with_control(BLOCK_MIPSEQ, cmp)
                return true
            }
            while b.controls[0].op == OP_MIPSXO_RCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 1 {
                    break
                }
                let cmp = v_0.args[0]
                if cmp.op != OP_MIPSSG_TZERO {
                    break
                }
                b.reset_with_control(BLOCK_MIPSEQ, cmp)
                return true
            }
            while b.controls[0].op == OP_MIPSXO_RCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 1 {
                    break
                }
                let cmp = v_0.args[0]
                if cmp.op != OP_MIPSSGT_UZERO {
                    break
                }
                b.reset_with_control(BLOCK_MIPSEQ, cmp)
                return true
            }
            while b.controls[0].op == OP_MIPSSGT_UCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 1 {
                    break
                }
                let x = v_0.args[0]
                b.reset_with_control(BLOCK_MIPSEQ, x)
                return true
            }
            while b.controls[0].op == OP_MIPSSGT_UZERO {
                let v_0 = b.controls[0]
                let x = v_0.args[0]
                b.reset_with_control(BLOCK_MIPSNE, x)
                return true
            }
            while b.controls[0].op == OP_MIPSSG_TCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let x = v_0.args[0]
                b.reset_with_control(BLOCK_MIPSLTZ, x)
                return true
            }
            while b.controls[0].op == OP_MIPSSG_TZERO {
                let v_0 = b.controls[0]
                let x = v_0.args[0]
                b.reset_with_control(BLOCK_MIPSGTZ, x)
                return true
            }
            while b.controls[0].op == OP_MIPSMOV_WCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                b.reset(BLOCK_FIRST)
                b.swap_successors()
                return true
            }
            while b.controls[0].op == OP_MIPSMOV_WCONST {
                let v_0 = b.controls[0]
                let c = aux_int_to_int32(v_0.aux_int)
                if not (c != 0) {
                    break
                }
                b.reset(BLOCK_FIRST)
                return true
            }
        }
    }
    return false
}
