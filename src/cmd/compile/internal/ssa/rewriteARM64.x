// Code generated from _gen/ARM64.rules using 'go generate'; DO NOT EDIT.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/rewriteARM64.go
module ssa

import cmd.compile.internal.types
import unsafe as _

//go:linkname rewrite_value_arm64 cmd/compile/internal/ssa.rewriteValueARM64
function rewrite_value_arm64(mutable v: &Value) -> boolean {
    when v.op is {
        OP_ARM64_ADC_SFLAGS => {
            return rewrite_value_arm64_op_arm64_adc_sflags(v)
        }
        OP_ARM64_ADD => {
            return rewrite_value_arm64_op_arm64_add(v)
        }
        OP_ARM64_ADD_SFLAGS => {
            return rewrite_value_arm64_op_arm64_add_sflags(v)
        }
        OP_ARM64_AD_DCONST => {
            return rewrite_value_arm64_op_arm64_ad_dconst(v)
        }
        OP_ARM64_AD_DSHIFT_LL => {
            return rewrite_value_arm64_op_arm64_ad_dshift_ll(v)
        }
        OP_ARM64_AD_DSHIFT_RA => {
            return rewrite_value_arm64_op_arm64_ad_dshift_ra(v)
        }
        OP_ARM64_AD_DSHIFT_RL => {
            return rewrite_value_arm64_op_arm64_ad_dshift_rl(v)
        }
        OP_ARM64_AND => {
            return rewrite_value_arm64_op_arm64_and(v)
        }
        OP_ARM64_AN_DCONST => {
            return rewrite_value_arm64_op_arm64_an_dconst(v)
        }
        OP_ARM64_AN_DSHIFT_LL => {
            return rewrite_value_arm64_op_arm64_an_dshift_ll(v)
        }
        OP_ARM64_AN_DSHIFT_RA => {
            return rewrite_value_arm64_op_arm64_an_dshift_ra(v)
        }
        OP_ARM64_AN_DSHIFT_RL => {
            return rewrite_value_arm64_op_arm64_an_dshift_rl(v)
        }
        OP_ARM64_AN_DSHIFT_RO => {
            return rewrite_value_arm64_op_arm64_an_dshift_ro(v)
        }
        OP_ARM64_BIC => {
            return rewrite_value_arm64_op_arm64_bic(v)
        }
        OP_ARM64_BI_CSHIFT_LL => {
            return rewrite_value_arm64_op_arm64_bi_cshift_ll(v)
        }
        OP_ARM64_BI_CSHIFT_RA => {
            return rewrite_value_arm64_op_arm64_bi_cshift_ra(v)
        }
        OP_ARM64_BI_CSHIFT_RL => {
            return rewrite_value_arm64_op_arm64_bi_cshift_rl(v)
        }
        OP_ARM64_BI_CSHIFT_RO => {
            return rewrite_value_arm64_op_arm64_bi_cshift_ro(v)
        }
        OP_ARM64_CMN => {
            return rewrite_value_arm64_op_arm64_cmn(v)
        }
        OP_ARM64_CMNW => {
            return rewrite_value_arm64_op_arm64_cmnw(v)
        }
        OP_ARM64_CMN_WCONST => {
            return rewrite_value_arm64_op_arm64_cmn_wconst(v)
        }
        OP_ARM64_CM_NCONST => {
            return rewrite_value_arm64_op_arm64_cm_nconst(v)
        }
        OP_ARM64_CM_NSHIFT_LL => {
            return rewrite_value_arm64_op_arm64_cm_nshift_ll(v)
        }
        OP_ARM64_CM_NSHIFT_RA => {
            return rewrite_value_arm64_op_arm64_cm_nshift_ra(v)
        }
        OP_ARM64_CM_NSHIFT_RL => {
            return rewrite_value_arm64_op_arm64_cm_nshift_rl(v)
        }
        OP_ARM64_CMP => {
            return rewrite_value_arm64_op_arm64_cmp(v)
        }
        OP_ARM64_CMPW => {
            return rewrite_value_arm64_op_arm64_cmpw(v)
        }
        OP_ARM64_CMP_WCONST => {
            return rewrite_value_arm64_op_arm64_cmp_wconst(v)
        }
        OP_ARM64_CM_PCONST => {
            return rewrite_value_arm64_op_arm64_cm_pconst(v)
        }
        OP_ARM64_CM_PSHIFT_LL => {
            return rewrite_value_arm64_op_arm64_cm_pshift_ll(v)
        }
        OP_ARM64_CM_PSHIFT_RA => {
            return rewrite_value_arm64_op_arm64_cm_pshift_ra(v)
        }
        OP_ARM64_CM_PSHIFT_RL => {
            return rewrite_value_arm64_op_arm64_cm_pshift_rl(v)
        }
        OP_ARM64_CSEL => {
            return rewrite_value_arm64_op_arm64_csel(v)
        }
        OP_ARM64_CSEL0 => {
            return rewrite_value_arm64_op_arm64_csel0(v)
        }
        OP_ARM64_CSETM => {
            return rewrite_value_arm64_op_arm64_csetm(v)
        }
        OP_ARM64_CSINC => {
            return rewrite_value_arm64_op_arm64_csinc(v)
        }
        OP_ARM64_CSINV => {
            return rewrite_value_arm64_op_arm64_csinv(v)
        }
        OP_ARM64_CSNEG => {
            return rewrite_value_arm64_op_arm64_csneg(v)
        }
        OP_ARM64_DIV => {
            return rewrite_value_arm64_op_arm64_div(v)
        }
        OP_ARM64_DIVW => {
            return rewrite_value_arm64_op_arm64_divw(v)
        }
        OP_ARM64_EON => {
            return rewrite_value_arm64_op_arm64_eon(v)
        }
        OP_ARM64_EO_NSHIFT_LL => {
            return rewrite_value_arm64_op_arm64_eo_nshift_ll(v)
        }
        OP_ARM64_EO_NSHIFT_RA => {
            return rewrite_value_arm64_op_arm64_eo_nshift_ra(v)
        }
        OP_ARM64_EO_NSHIFT_RL => {
            return rewrite_value_arm64_op_arm64_eo_nshift_rl(v)
        }
        OP_ARM64_EO_NSHIFT_RO => {
            return rewrite_value_arm64_op_arm64_eo_nshift_ro(v)
        }
        OP_ARM64_EQUAL => {
            return rewrite_value_arm64_op_arm64_equal(v)
        }
        OP_ARM64_FADDD => {
            return rewrite_value_arm64_op_arm64_faddd(v)
        }
        OP_ARM64_FADDS => {
            return rewrite_value_arm64_op_arm64_fadds(v)
        }
        OP_ARM64_FCMPD => {
            return rewrite_value_arm64_op_arm64_fcmpd(v)
        }
        OP_ARM64_FCMPS => {
            return rewrite_value_arm64_op_arm64_fcmps(v)
        }
        OP_ARM64_FCVTDS => {
            return rewrite_value_arm64_op_arm64_fcvtds(v)
        }
        OP_ARM64_FLDPQ => {
            return rewrite_value_arm64_op_arm64_fldpq(v)
        }
        OP_ARM64_FMOV_DFPGP => {
            return rewrite_value_arm64_op_arm64_fmov_dfpgp(v)
        }
        OP_ARM64_FMOV_DGPFP => {
            return rewrite_value_arm64_op_arm64_fmov_dgpfp(v)
        }
        OP_ARM64_FMOV_DLOAD => {
            return rewrite_value_arm64_op_arm64_fmov_dload(v)
        }
        OP_ARM64_FMOV_DLOADIDX => {
            return rewrite_value_arm64_op_arm64_fmov_dloadidx(v)
        }
        OP_ARM64_FMOV_DLOADIDX8 => {
            return rewrite_value_arm64_op_arm64_fmov_dloadidx8(v)
        }
        OP_ARM64_FMOV_DSTORE => {
            return rewrite_value_arm64_op_arm64_fmov_dstore(v)
        }
        OP_ARM64_FMOV_DSTOREIDX => {
            return rewrite_value_arm64_op_arm64_fmov_dstoreidx(v)
        }
        OP_ARM64_FMOV_DSTOREIDX8 => {
            return rewrite_value_arm64_op_arm64_fmov_dstoreidx8(v)
        }
        OP_ARM64_FMOV_QLOAD => {
            return rewrite_value_arm64_op_arm64_fmov_qload(v)
        }
        OP_ARM64_FMOV_QSTORE => {
            return rewrite_value_arm64_op_arm64_fmov_qstore(v)
        }
        OP_ARM64_FMOV_SLOAD => {
            return rewrite_value_arm64_op_arm64_fmov_sload(v)
        }
        OP_ARM64_FMOV_SLOADIDX => {
            return rewrite_value_arm64_op_arm64_fmov_sloadidx(v)
        }
        OP_ARM64_FMOV_SLOADIDX4 => {
            return rewrite_value_arm64_op_arm64_fmov_sloadidx4(v)
        }
        OP_ARM64_FMOV_SSTORE => {
            return rewrite_value_arm64_op_arm64_fmov_sstore(v)
        }
        OP_ARM64_FMOV_SSTOREIDX => {
            return rewrite_value_arm64_op_arm64_fmov_sstoreidx(v)
        }
        OP_ARM64_FMOV_SSTOREIDX4 => {
            return rewrite_value_arm64_op_arm64_fmov_sstoreidx4(v)
        }
        OP_ARM64_FMULD => {
            return rewrite_value_arm64_op_arm64_fmuld(v)
        }
        OP_ARM64_FMULS => {
            return rewrite_value_arm64_op_arm64_fmuls(v)
        }
        OP_ARM64_FNEGD => {
            return rewrite_value_arm64_op_arm64_fnegd(v)
        }
        OP_ARM64_FNEGS => {
            return rewrite_value_arm64_op_arm64_fnegs(v)
        }
        OP_ARM64_FNMULD => {
            return rewrite_value_arm64_op_arm64_fnmuld(v)
        }
        OP_ARM64_FNMULS => {
            return rewrite_value_arm64_op_arm64_fnmuls(v)
        }
        OP_ARM64_FSTPQ => {
            return rewrite_value_arm64_op_arm64_fstpq(v)
        }
        OP_ARM64_FSUBD => {
            return rewrite_value_arm64_op_arm64_fsubd(v)
        }
        OP_ARM64_FSUBS => {
            return rewrite_value_arm64_op_arm64_fsubs(v)
        }
        OP_ARM64_GREATER_EQUAL => {
            return rewrite_value_arm64_op_arm64_greater_equal(v)
        }
        OP_ARM64_GREATER_EQUAL_F => {
            return rewrite_value_arm64_op_arm64_greater_equal_f(v)
        }
        OP_ARM64_GREATER_EQUAL_NOOV => {
            return rewrite_value_arm64_op_arm64_greater_equal_noov(v)
        }
        OP_ARM64_GREATER_EQUAL_U => {
            return rewrite_value_arm64_op_arm64_greater_equal_u(v)
        }
        OP_ARM64_GREATER_THAN => {
            return rewrite_value_arm64_op_arm64_greater_than(v)
        }
        OP_ARM64_GREATER_THAN_F => {
            return rewrite_value_arm64_op_arm64_greater_than_f(v)
        }
        OP_ARM64_GREATER_THAN_U => {
            return rewrite_value_arm64_op_arm64_greater_than_u(v)
        }
        OP_ARM64_LDP => {
            return rewrite_value_arm64_op_arm64_ldp(v)
        }
        OP_ARM64_LESS_EQUAL => {
            return rewrite_value_arm64_op_arm64_less_equal(v)
        }
        OP_ARM64_LESS_EQUAL_F => {
            return rewrite_value_arm64_op_arm64_less_equal_f(v)
        }
        OP_ARM64_LESS_EQUAL_U => {
            return rewrite_value_arm64_op_arm64_less_equal_u(v)
        }
        OP_ARM64_LESS_THAN => {
            return rewrite_value_arm64_op_arm64_less_than(v)
        }
        OP_ARM64_LESS_THAN_F => {
            return rewrite_value_arm64_op_arm64_less_than_f(v)
        }
        OP_ARM64_LESS_THAN_NOOV => {
            return rewrite_value_arm64_op_arm64_less_than_noov(v)
        }
        OP_ARM64_LESS_THAN_U => {
            return rewrite_value_arm64_op_arm64_less_than_u(v)
        }
        OP_ARM64_LOWERED_PANIC_BOUNDS_CR => {
            return rewrite_value_arm64_op_arm64_lowered_panic_bounds_cr(v)
        }
        OP_ARM64_LOWERED_PANIC_BOUNDS_RC => {
            return rewrite_value_arm64_op_arm64_lowered_panic_bounds_rc(v)
        }
        OP_ARM64_LOWERED_PANIC_BOUNDS_RR => {
            return rewrite_value_arm64_op_arm64_lowered_panic_bounds_rr(v)
        }
        OP_ARM64_MADD => {
            return rewrite_value_arm64_op_arm64_madd(v)
        }
        OP_ARM64_MADDW => {
            return rewrite_value_arm64_op_arm64_maddw(v)
        }
        OP_ARM64_MNEG => {
            return rewrite_value_arm64_op_arm64_mneg(v)
        }
        OP_ARM64_MNEGW => {
            return rewrite_value_arm64_op_arm64_mnegw(v)
        }
        OP_ARM64_MOD => {
            return rewrite_value_arm64_op_arm64_mod(v)
        }
        OP_ARM64_MODW => {
            return rewrite_value_arm64_op_arm64_modw(v)
        }
        OP_ARM64_MOVB_ULOAD => {
            return rewrite_value_arm64_op_arm64_movb_uload(v)
        }
        OP_ARM64_MOVB_ULOADIDX => {
            return rewrite_value_arm64_op_arm64_movb_uloadidx(v)
        }
        OP_ARM64_MOVB_UREG => {
            return rewrite_value_arm64_op_arm64_movb_ureg(v)
        }
        OP_ARM64_MOV_BLOAD => {
            return rewrite_value_arm64_op_arm64_mov_bload(v)
        }
        OP_ARM64_MOV_BLOADIDX => {
            return rewrite_value_arm64_op_arm64_mov_bloadidx(v)
        }
        OP_ARM64_MOV_BREG => {
            return rewrite_value_arm64_op_arm64_mov_breg(v)
        }
        OP_ARM64_MOV_BSTORE => {
            return rewrite_value_arm64_op_arm64_mov_bstore(v)
        }
        OP_ARM64_MOV_BSTOREIDX => {
            return rewrite_value_arm64_op_arm64_mov_bstoreidx(v)
        }
        OP_ARM64_MOV_DLOAD => {
            return rewrite_value_arm64_op_arm64_mov_dload(v)
        }
        OP_ARM64_MOV_DLOADIDX => {
            return rewrite_value_arm64_op_arm64_mov_dloadidx(v)
        }
        OP_ARM64_MOV_DLOADIDX8 => {
            return rewrite_value_arm64_op_arm64_mov_dloadidx8(v)
        }
        OP_ARM64_MOV_DNOP => {
            return rewrite_value_arm64_op_arm64_mov_dnop(v)
        }
        OP_ARM64_MOV_DREG => {
            return rewrite_value_arm64_op_arm64_mov_dreg(v)
        }
        OP_ARM64_MOV_DSTORE => {
            return rewrite_value_arm64_op_arm64_mov_dstore(v)
        }
        OP_ARM64_MOV_DSTOREIDX => {
            return rewrite_value_arm64_op_arm64_mov_dstoreidx(v)
        }
        OP_ARM64_MOV_DSTOREIDX8 => {
            return rewrite_value_arm64_op_arm64_mov_dstoreidx8(v)
        }
        OP_ARM64_MOVH_ULOAD => {
            return rewrite_value_arm64_op_arm64_movh_uload(v)
        }
        OP_ARM64_MOVH_ULOADIDX => {
            return rewrite_value_arm64_op_arm64_movh_uloadidx(v)
        }
        OP_ARM64_MOVH_ULOADIDX2 => {
            return rewrite_value_arm64_op_arm64_movh_uloadidx2(v)
        }
        OP_ARM64_MOVH_UREG => {
            return rewrite_value_arm64_op_arm64_movh_ureg(v)
        }
        OP_ARM64_MOV_HLOAD => {
            return rewrite_value_arm64_op_arm64_mov_hload(v)
        }
        OP_ARM64_MOV_HLOADIDX => {
            return rewrite_value_arm64_op_arm64_mov_hloadidx(v)
        }
        OP_ARM64_MOV_HLOADIDX2 => {
            return rewrite_value_arm64_op_arm64_mov_hloadidx2(v)
        }
        OP_ARM64_MOV_HREG => {
            return rewrite_value_arm64_op_arm64_mov_hreg(v)
        }
        OP_ARM64_MOV_HSTORE => {
            return rewrite_value_arm64_op_arm64_mov_hstore(v)
        }
        OP_ARM64_MOV_HSTOREIDX => {
            return rewrite_value_arm64_op_arm64_mov_hstoreidx(v)
        }
        OP_ARM64_MOV_HSTOREIDX2 => {
            return rewrite_value_arm64_op_arm64_mov_hstoreidx2(v)
        }
        OP_ARM64_MOVW_ULOAD => {
            return rewrite_value_arm64_op_arm64_movw_uload(v)
        }
        OP_ARM64_MOVW_ULOADIDX => {
            return rewrite_value_arm64_op_arm64_movw_uloadidx(v)
        }
        OP_ARM64_MOVW_ULOADIDX4 => {
            return rewrite_value_arm64_op_arm64_movw_uloadidx4(v)
        }
        OP_ARM64_MOVW_UREG => {
            return rewrite_value_arm64_op_arm64_movw_ureg(v)
        }
        OP_ARM64_MOV_WLOAD => {
            return rewrite_value_arm64_op_arm64_mov_wload(v)
        }
        OP_ARM64_MOV_WLOADIDX => {
            return rewrite_value_arm64_op_arm64_mov_wloadidx(v)
        }
        OP_ARM64_MOV_WLOADIDX4 => {
            return rewrite_value_arm64_op_arm64_mov_wloadidx4(v)
        }
        OP_ARM64_MOV_WREG => {
            return rewrite_value_arm64_op_arm64_mov_wreg(v)
        }
        OP_ARM64_MOV_WSTORE => {
            return rewrite_value_arm64_op_arm64_mov_wstore(v)
        }
        OP_ARM64_MOV_WSTOREIDX => {
            return rewrite_value_arm64_op_arm64_mov_wstoreidx(v)
        }
        OP_ARM64_MOV_WSTOREIDX4 => {
            return rewrite_value_arm64_op_arm64_mov_wstoreidx4(v)
        }
        OP_ARM64_MSUB => {
            return rewrite_value_arm64_op_arm64_msub(v)
        }
        OP_ARM64_MSUBW => {
            return rewrite_value_arm64_op_arm64_msubw(v)
        }
        OP_ARM64_MUL => {
            return rewrite_value_arm64_op_arm64_mul(v)
        }
        OP_ARM64_MULW => {
            return rewrite_value_arm64_op_arm64_mulw(v)
        }
        OP_ARM64_MVN => {
            return rewrite_value_arm64_op_arm64_mvn(v)
        }
        OP_ARM64_MV_NSHIFT_LL => {
            return rewrite_value_arm64_op_arm64_mv_nshift_ll(v)
        }
        OP_ARM64_MV_NSHIFT_RA => {
            return rewrite_value_arm64_op_arm64_mv_nshift_ra(v)
        }
        OP_ARM64_MV_NSHIFT_RL => {
            return rewrite_value_arm64_op_arm64_mv_nshift_rl(v)
        }
        OP_ARM64_MV_NSHIFT_RO => {
            return rewrite_value_arm64_op_arm64_mv_nshift_ro(v)
        }
        OP_ARM64_NEG => {
            return rewrite_value_arm64_op_arm64_neg(v)
        }
        OP_ARM64_NE_GSHIFT_LL => {
            return rewrite_value_arm64_op_arm64_ne_gshift_ll(v)
        }
        OP_ARM64_NE_GSHIFT_RA => {
            return rewrite_value_arm64_op_arm64_ne_gshift_ra(v)
        }
        OP_ARM64_NE_GSHIFT_RL => {
            return rewrite_value_arm64_op_arm64_ne_gshift_rl(v)
        }
        OP_ARM64_NOT_EQUAL => {
            return rewrite_value_arm64_op_arm64_not_equal(v)
        }
        OP_ARM64_OR => {
            return rewrite_value_arm64_op_arm64_or(v)
        }
        OP_ARM64_ORN => {
            return rewrite_value_arm64_op_arm64_orn(v)
        }
        OP_ARM64_OR_NSHIFT_LL => {
            return rewrite_value_arm64_op_arm64_or_nshift_ll(v)
        }
        OP_ARM64_OR_NSHIFT_RA => {
            return rewrite_value_arm64_op_arm64_or_nshift_ra(v)
        }
        OP_ARM64_OR_NSHIFT_RL => {
            return rewrite_value_arm64_op_arm64_or_nshift_rl(v)
        }
        OP_ARM64_OR_NSHIFT_RO => {
            return rewrite_value_arm64_op_arm64_or_nshift_ro(v)
        }
        OP_ARM64_O_RCONST => {
            return rewrite_value_arm64_op_arm64_o_rconst(v)
        }
        OP_ARM64_O_RSHIFT_LL => {
            return rewrite_value_arm64_op_arm64_o_rshift_ll(v)
        }
        OP_ARM64_O_RSHIFT_RA => {
            return rewrite_value_arm64_op_arm64_o_rshift_ra(v)
        }
        OP_ARM64_O_RSHIFT_RL => {
            return rewrite_value_arm64_op_arm64_o_rshift_rl(v)
        }
        OP_ARM64_O_RSHIFT_RO => {
            return rewrite_value_arm64_op_arm64_o_rshift_ro(v)
        }
        OP_ARM64_REV => {
            return rewrite_value_arm64_op_arm64_rev(v)
        }
        OP_ARM64_REV16 => {
            return rewrite_value_arm64_op_arm64_rev16(v)
        }
        OP_ARM64_REVW => {
            return rewrite_value_arm64_op_arm64_revw(v)
        }
        OP_ARM64_ROR => {
            return rewrite_value_arm64_op_arm64_ror(v)
        }
        OP_ARM64_RORW => {
            return rewrite_value_arm64_op_arm64_rorw(v)
        }
        OP_ARM64_SBC_SFLAGS => {
            return rewrite_value_arm64_op_arm64_sbc_sflags(v)
        }
        OP_ARM64_SBFX => {
            return rewrite_value_arm64_op_arm64_sbfx(v)
        }
        OP_ARM64_SLL => {
            return rewrite_value_arm64_op_arm64_sll(v)
        }
        OP_ARM64_SL_LCONST => {
            return rewrite_value_arm64_op_arm64_sl_lconst(v)
        }
        OP_ARM64_SRA => {
            return rewrite_value_arm64_op_arm64_sra(v)
        }
        OP_ARM64_SR_ACONST => {
            return rewrite_value_arm64_op_arm64_sr_aconst(v)
        }
        OP_ARM64_SRL => {
            return rewrite_value_arm64_op_arm64_srl(v)
        }
        OP_ARM64_SR_LCONST => {
            return rewrite_value_arm64_op_arm64_sr_lconst(v)
        }
        OP_ARM64_STP => {
            return rewrite_value_arm64_op_arm64_stp(v)
        }
        OP_ARM64_SUB => {
            return rewrite_value_arm64_op_arm64_sub(v)
        }
        OP_ARM64_SU_BCONST => {
            return rewrite_value_arm64_op_arm64_su_bconst(v)
        }
        OP_ARM64_SU_BSHIFT_LL => {
            return rewrite_value_arm64_op_arm64_su_bshift_ll(v)
        }
        OP_ARM64_SU_BSHIFT_RA => {
            return rewrite_value_arm64_op_arm64_su_bshift_ra(v)
        }
        OP_ARM64_SU_BSHIFT_RL => {
            return rewrite_value_arm64_op_arm64_su_bshift_rl(v)
        }
        OP_ARM64_TST => {
            return rewrite_value_arm64_op_arm64_tst(v)
        }
        OP_ARM64_TSTW => {
            return rewrite_value_arm64_op_arm64_tstw(v)
        }
        OP_ARM64_TST_WCONST => {
            return rewrite_value_arm64_op_arm64_tst_wconst(v)
        }
        OP_ARM64_TS_TCONST => {
            return rewrite_value_arm64_op_arm64_ts_tconst(v)
        }
        OP_ARM64_TS_TSHIFT_LL => {
            return rewrite_value_arm64_op_arm64_ts_tshift_ll(v)
        }
        OP_ARM64_TS_TSHIFT_RA => {
            return rewrite_value_arm64_op_arm64_ts_tshift_ra(v)
        }
        OP_ARM64_TS_TSHIFT_RL => {
            return rewrite_value_arm64_op_arm64_ts_tshift_rl(v)
        }
        OP_ARM64_TS_TSHIFT_RO => {
            return rewrite_value_arm64_op_arm64_ts_tshift_ro(v)
        }
        OP_ARM64_UBFIZ => {
            return rewrite_value_arm64_op_arm64_ubfiz(v)
        }
        OP_ARM64_UBFX => {
            return rewrite_value_arm64_op_arm64_ubfx(v)
        }
        OP_ARM64_UDIV => {
            return rewrite_value_arm64_op_arm64_udiv(v)
        }
        OP_ARM64_UDIVW => {
            return rewrite_value_arm64_op_arm64_udivw(v)
        }
        OP_ARM64_UMOD => {
            return rewrite_value_arm64_op_arm64_umod(v)
        }
        OP_ARM64_UMODW => {
            return rewrite_value_arm64_op_arm64_umodw(v)
        }
        OP_ARM64_VBIF16_B => {
            return rewrite_value_arm64_op_arm64_vbif16_b(v)
        }
        OP_ARM64_VBIT16_B => {
            return rewrite_value_arm64_op_arm64_vbit16_b(v)
        }
        OP_ARM64_VDUP_BBCAST => {
            return rewrite_value_arm64_op_arm64_vdup_bbcast(v)
        }
        OP_ARM64_VFCVTL4_S => {
            return rewrite_value_arm64_op_arm64_vfcvtl4_s(v)
        }
        OP_ARM64_VMOV_DINS0 => {
            return rewrite_value_arm64_op_arm64_vmov_dins0(v)
        }
        OP_ARM64_VMOV_SINS0 => {
            return rewrite_value_arm64_op_arm64_vmov_sins0(v)
        }
        OP_ARM64_VPMULL2_D => {
            return rewrite_value_arm64_op_arm64_vpmull2_d(v)
        }
        OP_ARM64_VSHL16_B => {
            return rewrite_value_arm64_op_arm64_vshl16_b(v)
        }
        OP_ARM64_VSHL2_D => {
            return rewrite_value_arm64_op_arm64_vshl2_d(v)
        }
        OP_ARM64_VSHL4_S => {
            return rewrite_value_arm64_op_arm64_vshl4_s(v)
        }
        OP_ARM64_VSHL8_H => {
            return rewrite_value_arm64_op_arm64_vshl8_h(v)
        }
        OP_ARM64_VSHRN2_D => {
            return rewrite_value_arm64_op_arm64_vshrn2_d(v)
        }
        OP_ARM64_VSHRN4_S => {
            return rewrite_value_arm64_op_arm64_vshrn4_s(v)
        }
        OP_ARM64_VSHRN8_H => {
            return rewrite_value_arm64_op_arm64_vshrn8_h(v)
        }
        OP_ARM64_VSMULL16_B => {
            return rewrite_value_arm64_op_arm64_vsmull16_b(v)
        }
        OP_ARM64_VSMULL4_S => {
            return rewrite_value_arm64_op_arm64_vsmull4_s(v)
        }
        OP_ARM64_VSMULL8_H => {
            return rewrite_value_arm64_op_arm64_vsmull8_h(v)
        }
        OP_ARM64_VSQSHL16_BCONST => {
            return rewrite_value_arm64_op_arm64_vsqshl16_bconst(v)
        }
        OP_ARM64_VSQSHL2_DCONST => {
            return rewrite_value_arm64_op_arm64_vsqshl2_dconst(v)
        }
        OP_ARM64_VSQSHL4_SCONST => {
            return rewrite_value_arm64_op_arm64_vsqshl4_sconst(v)
        }
        OP_ARM64_VSQSHL8_HCONST => {
            return rewrite_value_arm64_op_arm64_vsqshl8_hconst(v)
        }
        OP_ARM64_VSSHLL16_B => {
            return rewrite_value_arm64_op_arm64_vsshll16_b(v)
        }
        OP_ARM64_VSSHLL4_S => {
            return rewrite_value_arm64_op_arm64_vsshll4_s(v)
        }
        OP_ARM64_VSSHLL8_H => {
            return rewrite_value_arm64_op_arm64_vsshll8_h(v)
        }
        OP_ARM64_VSSHR16_B => {
            return rewrite_value_arm64_op_arm64_vsshr16_b(v)
        }
        OP_ARM64_VSSHR2_D => {
            return rewrite_value_arm64_op_arm64_vsshr2_d(v)
        }
        OP_ARM64_VSSHR4_S => {
            return rewrite_value_arm64_op_arm64_vsshr4_s(v)
        }
        OP_ARM64_VSSHR8_H => {
            return rewrite_value_arm64_op_arm64_vsshr8_h(v)
        }
        OP_ARM64_VSXTL16_B => {
            return rewrite_value_arm64_op_arm64_vsxtl16_b(v)
        }
        OP_ARM64_VSXTL4_S => {
            return rewrite_value_arm64_op_arm64_vsxtl4_s(v)
        }
        OP_ARM64_VSXTL8_H => {
            return rewrite_value_arm64_op_arm64_vsxtl8_h(v)
        }
        OP_ARM64_VUMULL16_B => {
            return rewrite_value_arm64_op_arm64_vumull16_b(v)
        }
        OP_ARM64_VUMULL4_S => {
            return rewrite_value_arm64_op_arm64_vumull4_s(v)
        }
        OP_ARM64_VUMULL8_H => {
            return rewrite_value_arm64_op_arm64_vumull8_h(v)
        }
        OP_ARM64_VUQSHL16_BCONST => {
            return rewrite_value_arm64_op_arm64_vuqshl16_bconst(v)
        }
        OP_ARM64_VUQSHL2_DCONST => {
            return rewrite_value_arm64_op_arm64_vuqshl2_dconst(v)
        }
        OP_ARM64_VUQSHL4_SCONST => {
            return rewrite_value_arm64_op_arm64_vuqshl4_sconst(v)
        }
        OP_ARM64_VUQSHL8_HCONST => {
            return rewrite_value_arm64_op_arm64_vuqshl8_hconst(v)
        }
        OP_ARM64_VUSHLL16_B => {
            return rewrite_value_arm64_op_arm64_vushll16_b(v)
        }
        OP_ARM64_VUSHLL4_S => {
            return rewrite_value_arm64_op_arm64_vushll4_s(v)
        }
        OP_ARM64_VUSHLL8_H => {
            return rewrite_value_arm64_op_arm64_vushll8_h(v)
        }
        OP_ARM64_VUSHR16_B => {
            return rewrite_value_arm64_op_arm64_vushr16_b(v)
        }
        OP_ARM64_VUSHR2_D => {
            return rewrite_value_arm64_op_arm64_vushr2_d(v)
        }
        OP_ARM64_VUSHR4_S => {
            return rewrite_value_arm64_op_arm64_vushr4_s(v)
        }
        OP_ARM64_VUSHR8_H => {
            return rewrite_value_arm64_op_arm64_vushr8_h(v)
        }
        OP_ARM64_VUXTL16_B => {
            return rewrite_value_arm64_op_arm64_vuxtl16_b(v)
        }
        OP_ARM64_VUXTL4_S => {
            return rewrite_value_arm64_op_arm64_vuxtl4_s(v)
        }
        OP_ARM64_VUXTL8_H => {
            return rewrite_value_arm64_op_arm64_vuxtl8_h(v)
        }
        OP_ARM64_XOR => {
            return rewrite_value_arm64_op_arm64_xor(v)
        }
        OP_ARM64_XO_RCONST => {
            return rewrite_value_arm64_op_arm64_xo_rconst(v)
        }
        OP_ARM64_XO_RSHIFT_LL => {
            return rewrite_value_arm64_op_arm64_xo_rshift_ll(v)
        }
        OP_ARM64_XO_RSHIFT_RA => {
            return rewrite_value_arm64_op_arm64_xo_rshift_ra(v)
        }
        OP_ARM64_XO_RSHIFT_RL => {
            return rewrite_value_arm64_op_arm64_xo_rshift_rl(v)
        }
        OP_ARM64_XO_RSHIFT_RO => {
            return rewrite_value_arm64_op_arm64_xo_rshift_ro(v)
        }
        OP_ABS => {
            v.op = OP_ARM64_FABSD
            return true
        }
        OP_ABS_FLOAT32X4 => {
            v.op = OP_ARM64_VFABS4_S
            return true
        }
        OP_ABS_FLOAT64X2 => {
            v.op = OP_ARM64_VFABS2_D
            return true
        }
        OP_ABS_INT16X8 => {
            v.op = OP_ARM64_VABS8_H
            return true
        }
        OP_ABS_INT32X4 => {
            v.op = OP_ARM64_VABS4_S
            return true
        }
        OP_ABS_INT64X2 => {
            v.op = OP_ARM64_VABS2_D
            return true
        }
        OP_ABS_INT8X16 => {
            v.op = OP_ARM64_VABS16_B
            return true
        }
        OP_ADD16 => {
            v.op = OP_ARM64_ADD
            return true
        }
        OP_ADD32 => {
            v.op = OP_ARM64_ADD
            return true
        }
        OP_ADD32_F => {
            v.op = OP_ARM64_FADDS
            return true
        }
        OP_ADD64 => {
            v.op = OP_ARM64_ADD
            return true
        }
        OP_ADD64_F => {
            v.op = OP_ARM64_FADDD
            return true
        }
        OP_ADD8 => {
            v.op = OP_ARM64_ADD
            return true
        }
        OP_ADD_FLOAT32X4 => {
            v.op = OP_ARM64_VFADD4_S
            return true
        }
        OP_ADD_FLOAT64X2 => {
            v.op = OP_ARM64_VFADD2_D
            return true
        }
        OP_ADD_INT16X8 => {
            v.op = OP_ARM64_VADD8_H
            return true
        }
        OP_ADD_INT32X4 => {
            v.op = OP_ARM64_VADD4_S
            return true
        }
        OP_ADD_INT64X2 => {
            v.op = OP_ARM64_VADD2_D
            return true
        }
        OP_ADD_INT8X16 => {
            v.op = OP_ARM64_VADD16_B
            return true
        }
        OP_ADD_PTR => {
            v.op = OP_ARM64_ADD
            return true
        }
        OP_ADD_SATURATED_INT16X8 => {
            v.op = OP_ARM64_VSQADD8_H
            return true
        }
        OP_ADD_SATURATED_INT32X4 => {
            v.op = OP_ARM64_VSQADD4_S
            return true
        }
        OP_ADD_SATURATED_INT64X2 => {
            v.op = OP_ARM64_VSQADD2_D
            return true
        }
        OP_ADD_SATURATED_INT8X16 => {
            v.op = OP_ARM64_VSQADD16_B
            return true
        }
        OP_ADD_SATURATED_UINT16X8 => {
            v.op = OP_ARM64_VUQADD8_H
            return true
        }
        OP_ADD_SATURATED_UINT32X4 => {
            v.op = OP_ARM64_VUQADD4_S
            return true
        }
        OP_ADD_SATURATED_UINT64X2 => {
            v.op = OP_ARM64_VUQADD2_D
            return true
        }
        OP_ADD_SATURATED_UINT8X16 => {
            v.op = OP_ARM64_VUQADD16_B
            return true
        }
        OP_ADD_UINT16X8 => {
            v.op = OP_ARM64_VADD8_H
            return true
        }
        OP_ADD_UINT32X4 => {
            v.op = OP_ARM64_VADD4_S
            return true
        }
        OP_ADD_UINT64X2 => {
            v.op = OP_ARM64_VADD2_D
            return true
        }
        OP_ADD_UINT8X16 => {
            v.op = OP_ARM64_VADD16_B
            return true
        }
        OP_ADDR => {
            return rewrite_value_arm64_op_addr(v)
        }
        OP_AND16 => {
            v.op = OP_ARM64_AND
            return true
        }
        OP_AND32 => {
            v.op = OP_ARM64_AND
            return true
        }
        OP_AND64 => {
            v.op = OP_ARM64_AND
            return true
        }
        OP_AND8 => {
            v.op = OP_ARM64_AND
            return true
        }
        OP_AND_B => {
            v.op = OP_ARM64_AND
            return true
        }
        OP_AND_INT16X8 => {
            v.op = OP_ARM64_VAND16_B
            return true
        }
        OP_AND_INT32X4 => {
            v.op = OP_ARM64_VAND16_B
            return true
        }
        OP_AND_INT64X2 => {
            v.op = OP_ARM64_VAND16_B
            return true
        }
        OP_AND_INT8X16 => {
            v.op = OP_ARM64_VAND16_B
            return true
        }
        OP_AND_NOT_INT16X8 => {
            v.op = OP_ARM64_VBIC16_B
            return true
        }
        OP_AND_NOT_INT32X4 => {
            v.op = OP_ARM64_VBIC16_B
            return true
        }
        OP_AND_NOT_INT64X2 => {
            v.op = OP_ARM64_VBIC16_B
            return true
        }
        OP_AND_NOT_INT8X16 => {
            v.op = OP_ARM64_VBIC16_B
            return true
        }
        OP_AND_NOT_UINT16X8 => {
            v.op = OP_ARM64_VBIC16_B
            return true
        }
        OP_AND_NOT_UINT32X4 => {
            v.op = OP_ARM64_VBIC16_B
            return true
        }
        OP_AND_NOT_UINT64X2 => {
            v.op = OP_ARM64_VBIC16_B
            return true
        }
        OP_AND_NOT_UINT8X16 => {
            v.op = OP_ARM64_VBIC16_B
            return true
        }
        OP_AND_UINT16X8 => {
            v.op = OP_ARM64_VAND16_B
            return true
        }
        OP_AND_UINT32X4 => {
            v.op = OP_ARM64_VAND16_B
            return true
        }
        OP_AND_UINT64X2 => {
            v.op = OP_ARM64_VAND16_B
            return true
        }
        OP_AND_UINT8X16 => {
            v.op = OP_ARM64_VAND16_B
            return true
        }
        OP_ATOMIC_ADD32 => {
            v.op = OP_ARM64_LOWERED_ATOMIC_ADD32
            return true
        }
        OP_ATOMIC_ADD32_VARIANT => {
            v.op = OP_ARM64_LOWERED_ATOMIC_ADD32_VARIANT
            return true
        }
        OP_ATOMIC_ADD64 => {
            v.op = OP_ARM64_LOWERED_ATOMIC_ADD64
            return true
        }
        OP_ATOMIC_ADD64_VARIANT => {
            v.op = OP_ARM64_LOWERED_ATOMIC_ADD64_VARIANT
            return true
        }
        OP_ATOMIC_AND32VALUE => {
            v.op = OP_ARM64_LOWERED_ATOMIC_AND32
            return true
        }
        OP_ATOMIC_AND32VALUE_VARIANT => {
            v.op = OP_ARM64_LOWERED_ATOMIC_AND32_VARIANT
            return true
        }
        OP_ATOMIC_AND64VALUE => {
            v.op = OP_ARM64_LOWERED_ATOMIC_AND64
            return true
        }
        OP_ATOMIC_AND64VALUE_VARIANT => {
            v.op = OP_ARM64_LOWERED_ATOMIC_AND64_VARIANT
            return true
        }
        OP_ATOMIC_AND8VALUE => {
            v.op = OP_ARM64_LOWERED_ATOMIC_AND8
            return true
        }
        OP_ATOMIC_AND8VALUE_VARIANT => {
            v.op = OP_ARM64_LOWERED_ATOMIC_AND8_VARIANT
            return true
        }
        OP_ATOMIC_COMPARE_AND_SWAP32 => {
            v.op = OP_ARM64_LOWERED_ATOMIC_CAS32
            return true
        }
        OP_ATOMIC_COMPARE_AND_SWAP32_VARIANT => {
            v.op = OP_ARM64_LOWERED_ATOMIC_CAS32_VARIANT
            return true
        }
        OP_ATOMIC_COMPARE_AND_SWAP64 => {
            v.op = OP_ARM64_LOWERED_ATOMIC_CAS64
            return true
        }
        OP_ATOMIC_COMPARE_AND_SWAP64_VARIANT => {
            v.op = OP_ARM64_LOWERED_ATOMIC_CAS64_VARIANT
            return true
        }
        OP_ATOMIC_EXCHANGE32 => {
            v.op = OP_ARM64_LOWERED_ATOMIC_EXCHANGE32
            return true
        }
        OP_ATOMIC_EXCHANGE32_VARIANT => {
            v.op = OP_ARM64_LOWERED_ATOMIC_EXCHANGE32_VARIANT
            return true
        }
        OP_ATOMIC_EXCHANGE64 => {
            v.op = OP_ARM64_LOWERED_ATOMIC_EXCHANGE64
            return true
        }
        OP_ATOMIC_EXCHANGE64_VARIANT => {
            v.op = OP_ARM64_LOWERED_ATOMIC_EXCHANGE64_VARIANT
            return true
        }
        OP_ATOMIC_EXCHANGE8 => {
            v.op = OP_ARM64_LOWERED_ATOMIC_EXCHANGE8
            return true
        }
        OP_ATOMIC_EXCHANGE8_VARIANT => {
            v.op = OP_ARM64_LOWERED_ATOMIC_EXCHANGE8_VARIANT
            return true
        }
        OP_ATOMIC_LOAD32 => {
            v.op = OP_ARM64_LDARW
            return true
        }
        OP_ATOMIC_LOAD64 => {
            v.op = OP_ARM64_LDAR
            return true
        }
        OP_ATOMIC_LOAD8 => {
            v.op = OP_ARM64_LDARB
            return true
        }
        OP_ATOMIC_LOAD_PTR => {
            v.op = OP_ARM64_LDAR
            return true
        }
        OP_ATOMIC_OR32VALUE => {
            v.op = OP_ARM64_LOWERED_ATOMIC_OR32
            return true
        }
        OP_ATOMIC_OR32VALUE_VARIANT => {
            v.op = OP_ARM64_LOWERED_ATOMIC_OR32_VARIANT
            return true
        }
        OP_ATOMIC_OR64VALUE => {
            v.op = OP_ARM64_LOWERED_ATOMIC_OR64
            return true
        }
        OP_ATOMIC_OR64VALUE_VARIANT => {
            v.op = OP_ARM64_LOWERED_ATOMIC_OR64_VARIANT
            return true
        }
        OP_ATOMIC_OR8VALUE => {
            v.op = OP_ARM64_LOWERED_ATOMIC_OR8
            return true
        }
        OP_ATOMIC_OR8VALUE_VARIANT => {
            v.op = OP_ARM64_LOWERED_ATOMIC_OR8_VARIANT
            return true
        }
        OP_ATOMIC_STORE32 => {
            v.op = OP_ARM64_STLRW
            return true
        }
        OP_ATOMIC_STORE64 => {
            v.op = OP_ARM64_STLR
            return true
        }
        OP_ATOMIC_STORE8 => {
            v.op = OP_ARM64_STLRB
            return true
        }
        OP_ATOMIC_STORE_PTR_NO_WB => {
            v.op = OP_ARM64_STLR
            return true
        }
        OP_AVERAGE_INT16X8 => {
            v.op = OP_ARM64_VSRHADD8_H
            return true
        }
        OP_AVERAGE_INT32X4 => {
            v.op = OP_ARM64_VSRHADD4_S
            return true
        }
        OP_AVERAGE_INT8X16 => {
            v.op = OP_ARM64_VSRHADD16_B
            return true
        }
        OP_AVERAGE_UINT16X8 => {
            v.op = OP_ARM64_VURHADD8_H
            return true
        }
        OP_AVERAGE_UINT32X4 => {
            v.op = OP_ARM64_VURHADD4_S
            return true
        }
        OP_AVERAGE_UINT8X16 => {
            v.op = OP_ARM64_VURHADD16_B
            return true
        }
        OP_AVG64U => {
            return rewrite_value_arm64_op_avg64u(v)
        }
        OP_BIT_LEN16 => {
            return rewrite_value_arm64_op_bit_len16(v)
        }
        OP_BIT_LEN32 => {
            return rewrite_value_arm64_op_bit_len32(v)
        }
        OP_BIT_LEN64 => {
            return rewrite_value_arm64_op_bit_len64(v)
        }
        OP_BIT_LEN8 => {
            return rewrite_value_arm64_op_bit_len8(v)
        }
        OP_BIT_REV16 => {
            return rewrite_value_arm64_op_bit_rev16(v)
        }
        OP_BIT_REV32 => {
            v.op = OP_ARM64_RBITW
            return true
        }
        OP_BIT_REV64 => {
            v.op = OP_ARM64_RBIT
            return true
        }
        OP_BIT_REV8 => {
            return rewrite_value_arm64_op_bit_rev8(v)
        }
        OP_BSWAP16 => {
            v.op = OP_ARM64_REV16_W
            return true
        }
        OP_BSWAP32 => {
            v.op = OP_ARM64_REVW
            return true
        }
        OP_BSWAP64 => {
            v.op = OP_ARM64_REV
            return true
        }
        OP_CEIL => {
            v.op = OP_ARM64_FRINTPD
            return true
        }
        OP_CEIL_FLOAT32X4 => {
            v.op = OP_ARM64_VFRINTP4_S
            return true
        }
        OP_CEIL_FLOAT64X2 => {
            v.op = OP_ARM64_VFRINTP2_D
            return true
        }
        OP_CLOSURE_CALL => {
            v.op = OP_ARM64_CAL_LCLOSURE
            return true
        }
        OP_COM16 => {
            v.op = OP_ARM64_MVN
            return true
        }
        OP_COM32 => {
            v.op = OP_ARM64_MVN
            return true
        }
        OP_COM64 => {
            v.op = OP_ARM64_MVN
            return true
        }
        OP_COM8 => {
            v.op = OP_ARM64_MVN
            return true
        }
        OP_CONCAT_ADD_PAIRS_FLOAT32X4 => {
            v.op = OP_ARM64_VFADDP4_S
            return true
        }
        OP_CONCAT_ADD_PAIRS_FLOAT64X2 => {
            v.op = OP_ARM64_VFADDP2_D
            return true
        }
        OP_CONCAT_ADD_PAIRS_INT16X8 => {
            v.op = OP_ARM64_VADDP8_H
            return true
        }
        OP_CONCAT_ADD_PAIRS_INT32X4 => {
            v.op = OP_ARM64_VADDP4_S
            return true
        }
        OP_CONCAT_ADD_PAIRS_INT64X2 => {
            v.op = OP_ARM64_VADDP2_D
            return true
        }
        OP_CONCAT_ADD_PAIRS_UINT16X8 => {
            v.op = OP_ARM64_VADDP8_H
            return true
        }
        OP_CONCAT_ADD_PAIRS_UINT32X4 => {
            v.op = OP_ARM64_VADDP4_S
            return true
        }
        OP_CONCAT_ADD_PAIRS_UINT64X2 => {
            v.op = OP_ARM64_VADDP2_D
            return true
        }
        OP_CONCAT_EVEN_INT16X8 => {
            v.op = OP_ARM64_VUZP18_H
            return true
        }
        OP_CONCAT_EVEN_INT32X4 => {
            v.op = OP_ARM64_VUZP14_S
            return true
        }
        OP_CONCAT_EVEN_INT64X2 => {
            v.op = OP_ARM64_VUZP12_D
            return true
        }
        OP_CONCAT_EVEN_INT8X16 => {
            v.op = OP_ARM64_VUZP116_B
            return true
        }
        OP_CONCAT_EVEN_UINT16X8 => {
            v.op = OP_ARM64_VUZP18_H
            return true
        }
        OP_CONCAT_EVEN_UINT32X4 => {
            v.op = OP_ARM64_VUZP14_S
            return true
        }
        OP_CONCAT_EVEN_UINT64X2 => {
            v.op = OP_ARM64_VUZP12_D
            return true
        }
        OP_CONCAT_EVEN_UINT8X16 => {
            v.op = OP_ARM64_VUZP116_B
            return true
        }
        OP_CONCAT_ODD_INT16X8 => {
            v.op = OP_ARM64_VUZP28_H
            return true
        }
        OP_CONCAT_ODD_INT32X4 => {
            v.op = OP_ARM64_VUZP24_S
            return true
        }
        OP_CONCAT_ODD_INT64X2 => {
            v.op = OP_ARM64_VUZP22_D
            return true
        }
        OP_CONCAT_ODD_INT8X16 => {
            v.op = OP_ARM64_VUZP216_B
            return true
        }
        OP_CONCAT_ODD_UINT16X8 => {
            v.op = OP_ARM64_VUZP28_H
            return true
        }
        OP_CONCAT_ODD_UINT32X4 => {
            v.op = OP_ARM64_VUZP24_S
            return true
        }
        OP_CONCAT_ODD_UINT64X2 => {
            v.op = OP_ARM64_VUZP22_D
            return true
        }
        OP_CONCAT_ODD_UINT8X16 => {
            v.op = OP_ARM64_VUZP216_B
            return true
        }
        OP_CONCAT_SHIFT_BYTES_RIGHT_UINT8X16 => {
            v.op = OP_ARM64_VEXT16_B
            return true
        }
        OP_COND_SELECT => {
            return rewrite_value_arm64_op_cond_select(v)
        }
        OP_CONST16 => {
            return rewrite_value_arm64_op_const16(v)
        }
        OP_CONST32 => {
            return rewrite_value_arm64_op_const32(v)
        }
        OP_CONST32_F => {
            return rewrite_value_arm64_op_const32_f(v)
        }
        OP_CONST64 => {
            return rewrite_value_arm64_op_const64(v)
        }
        OP_CONST64_F => {
            return rewrite_value_arm64_op_const64_f(v)
        }
        OP_CONST8 => {
            return rewrite_value_arm64_op_const8(v)
        }
        OP_CONST_BOOL => {
            return rewrite_value_arm64_op_const_bool(v)
        }
        OP_CONST_NIL => {
            return rewrite_value_arm64_op_const_nil(v)
        }
        OP_CONVERT_LO2_TO_FLOAT64_FLOAT32X4 => {
            v.op = OP_ARM64_VFCVTL4_S
            return true
        }
        OP_CONVERT_TO_FLOAT32_FLOAT64X2 => {
            v.op = OP_ARM64_VFCVTN2_D
            return true
        }
        OP_CONVERT_TO_FLOAT32_INT32X4 => {
            v.op = OP_ARM64_VSCVTF4_S
            return true
        }
        OP_CONVERT_TO_FLOAT32_UINT32X4 => {
            v.op = OP_ARM64_VUCVTF4_S
            return true
        }
        OP_CONVERT_TO_FLOAT64_INT64X2 => {
            v.op = OP_ARM64_VSCVTF2_D
            return true
        }
        OP_CONVERT_TO_FLOAT64_UINT64X2 => {
            v.op = OP_ARM64_VUCVTF2_D
            return true
        }
        OP_CONVERT_TO_INT32_FLOAT32X4 => {
            v.op = OP_ARM64_VFCVTZS4_S
            return true
        }
        OP_CONVERT_TO_INT64_FLOAT64X2 => {
            v.op = OP_ARM64_VFCVTZS2_D
            return true
        }
        OP_CONVERT_TO_UINT32_FLOAT32X4 => {
            v.op = OP_ARM64_VFCVTZU4_S
            return true
        }
        OP_CONVERT_TO_UINT64_FLOAT64X2 => {
            v.op = OP_ARM64_VFCVTZU2_D
            return true
        }
        OP_CTZ16 => {
            return rewrite_value_arm64_op_ctz16(v)
        }
        OP_CTZ16_NON_ZERO => {
            v.op = OP_CTZ32
            return true
        }
        OP_CTZ32 => {
            return rewrite_value_arm64_op_ctz32(v)
        }
        OP_CTZ32_NON_ZERO => {
            v.op = OP_CTZ32
            return true
        }
        OP_CTZ64 => {
            return rewrite_value_arm64_op_ctz64(v)
        }
        OP_CTZ64_NON_ZERO => {
            v.op = OP_CTZ64
            return true
        }
        OP_CTZ8 => {
            return rewrite_value_arm64_op_ctz8(v)
        }
        OP_CTZ8_NON_ZERO => {
            v.op = OP_CTZ32
            return true
        }
        OP_CVT32_FTO32 => {
            v.op = OP_ARM64_FCVTZSSW
            return true
        }
        OP_CVT32_FTO32_U => {
            v.op = OP_ARM64_FCVTZUSW
            return true
        }
        OP_CVT32_FTO64 => {
            v.op = OP_ARM64_FCVTZSS
            return true
        }
        OP_CVT32_FTO64_F => {
            v.op = OP_ARM64_FCVTSD
            return true
        }
        OP_CVT32_FTO64_U => {
            v.op = OP_ARM64_FCVTZUS
            return true
        }
        OP_CVT32_UTO32_F => {
            v.op = OP_ARM64_UCVTFWS
            return true
        }
        OP_CVT32_UTO64_F => {
            v.op = OP_ARM64_UCVTFWD
            return true
        }
        OP_CVT32TO32_F => {
            v.op = OP_ARM64_SCVTFWS
            return true
        }
        OP_CVT32TO64_F => {
            v.op = OP_ARM64_SCVTFWD
            return true
        }
        OP_CVT64_FTO32 => {
            v.op = OP_ARM64_FCVTZSDW
            return true
        }
        OP_CVT64_FTO32_F => {
            v.op = OP_ARM64_FCVTDS
            return true
        }
        OP_CVT64_FTO32_U => {
            v.op = OP_ARM64_FCVTZUDW
            return true
        }
        OP_CVT64_FTO64 => {
            v.op = OP_ARM64_FCVTZSD
            return true
        }
        OP_CVT64_FTO64_U => {
            v.op = OP_ARM64_FCVTZUD
            return true
        }
        OP_CVT64_UTO32_F => {
            v.op = OP_ARM64_UCVTFS
            return true
        }
        OP_CVT64_UTO64_F => {
            v.op = OP_ARM64_UCVTFD
            return true
        }
        OP_CVT64TO32_F => {
            v.op = OP_ARM64_SCVTFS
            return true
        }
        OP_CVT64TO64_F => {
            v.op = OP_ARM64_SCVTFD
            return true
        }
        OP_CVT_BOOL_TO_UINT8 => {
            v.op = OP_COPY
            return true
        }
        OP_DIV16 => {
            return rewrite_value_arm64_op_div16(v)
        }
        OP_DIV16U => {
            return rewrite_value_arm64_op_div16u(v)
        }
        OP_DIV32 => {
            return rewrite_value_arm64_op_div32(v)
        }
        OP_DIV32_F => {
            v.op = OP_ARM64_FDIVS
            return true
        }
        OP_DIV32U => {
            v.op = OP_ARM64_UDIVW
            return true
        }
        OP_DIV64 => {
            return rewrite_value_arm64_op_div64(v)
        }
        OP_DIV64_F => {
            v.op = OP_ARM64_FDIVD
            return true
        }
        OP_DIV64U => {
            v.op = OP_ARM64_UDIV
            return true
        }
        OP_DIV8 => {
            return rewrite_value_arm64_op_div8(v)
        }
        OP_DIV8U => {
            return rewrite_value_arm64_op_div8u(v)
        }
        OP_DIV_FLOAT32X4 => {
            v.op = OP_ARM64_VFDIV4_S
            return true
        }
        OP_DIV_FLOAT64X2 => {
            v.op = OP_ARM64_VFDIV2_D
            return true
        }
        OP_EQ16 => {
            return rewrite_value_arm64_op_eq16(v)
        }
        OP_EQ32 => {
            return rewrite_value_arm64_op_eq32(v)
        }
        OP_EQ32_F => {
            return rewrite_value_arm64_op_eq32_f(v)
        }
        OP_EQ64 => {
            return rewrite_value_arm64_op_eq64(v)
        }
        OP_EQ64_F => {
            return rewrite_value_arm64_op_eq64_f(v)
        }
        OP_EQ8 => {
            return rewrite_value_arm64_op_eq8(v)
        }
        OP_EQ_B => {
            return rewrite_value_arm64_op_eq_b(v)
        }
        OP_EQ_PTR => {
            return rewrite_value_arm64_op_eq_ptr(v)
        }
        OP_EQUAL_FLOAT32X4 => {
            v.op = OP_ARM64_VFCMEQ4_S
            return true
        }
        OP_EQUAL_FLOAT64X2 => {
            v.op = OP_ARM64_VFCMEQ2_D
            return true
        }
        OP_EQUAL_INT16X8 => {
            v.op = OP_ARM64_VCMEQ8_H
            return true
        }
        OP_EQUAL_INT32X4 => {
            v.op = OP_ARM64_VCMEQ4_S
            return true
        }
        OP_EQUAL_INT64X2 => {
            v.op = OP_ARM64_VCMEQ2_D
            return true
        }
        OP_EQUAL_INT8X16 => {
            v.op = OP_ARM64_VCMEQ16_B
            return true
        }
        OP_EQUAL_UINT16X8 => {
            v.op = OP_ARM64_VCMEQ8_H
            return true
        }
        OP_EQUAL_UINT32X4 => {
            v.op = OP_ARM64_VCMEQ4_S
            return true
        }
        OP_EQUAL_UINT64X2 => {
            v.op = OP_ARM64_VCMEQ2_D
            return true
        }
        OP_EQUAL_UINT8X16 => {
            v.op = OP_ARM64_VCMEQ16_B
            return true
        }
        OP_EXTEND_LO2_TO_INT64_INT32X4 => {
            v.op = OP_ARM64_VSXTL4_S
            return true
        }
        OP_EXTEND_LO2_TO_UINT64_UINT32X4 => {
            v.op = OP_ARM64_VUXTL4_S
            return true
        }
        OP_EXTEND_LO4_TO_INT32_INT16X8 => {
            v.op = OP_ARM64_VSXTL8_H
            return true
        }
        OP_EXTEND_LO4_TO_UINT32_UINT16X8 => {
            v.op = OP_ARM64_VUXTL8_H
            return true
        }
        OP_EXTEND_LO8_TO_INT16_INT8X16 => {
            v.op = OP_ARM64_VSXTL16_B
            return true
        }
        OP_EXTEND_LO8_TO_UINT16_UINT8X16 => {
            v.op = OP_ARM64_VUXTL16_B
            return true
        }
        OP_FMA => {
            return rewrite_value_arm64_op_fma(v)
        }
        OP_FLOOR => {
            v.op = OP_ARM64_FRINTMD
            return true
        }
        OP_FLOOR_FLOAT32X4 => {
            v.op = OP_ARM64_VFRINTM4_S
            return true
        }
        OP_FLOOR_FLOAT64X2 => {
            v.op = OP_ARM64_VFRINTM2_D
            return true
        }
        OP_GET_CALLER_PC => {
            v.op = OP_ARM64_LOWERED_GET_CALLER_PC
            return true
        }
        OP_GET_CALLER_SP => {
            v.op = OP_ARM64_LOWERED_GET_CALLER_SP
            return true
        }
        OP_GET_CLOSURE_PTR => {
            v.op = OP_ARM64_LOWERED_GET_CLOSURE_PTR
            return true
        }
        OP_GET_ELEM_FLOAT32X4 => {
            v.op = OP_ARM64_VDUP_SEXTR
            return true
        }
        OP_GET_ELEM_FLOAT64X2 => {
            v.op = OP_ARM64_VDUP_DEXTR
            return true
        }
        OP_GET_ELEM_INT16X8 => {
            v.op = OP_ARM64_VMOV_HEXTR
            return true
        }
        OP_GET_ELEM_INT32X4 => {
            v.op = OP_ARM64_VMOV_SEXTR
            return true
        }
        OP_GET_ELEM_INT64X2 => {
            v.op = OP_ARM64_VMOV_DEXTR
            return true
        }
        OP_GET_ELEM_INT8X16 => {
            v.op = OP_ARM64_VMOV_BEXTR
            return true
        }
        OP_GET_ELEM_UINT16X8 => {
            v.op = OP_ARM64_VMOV_HEXTR
            return true
        }
        OP_GET_ELEM_UINT32X4 => {
            v.op = OP_ARM64_VMOV_SEXTR
            return true
        }
        OP_GET_ELEM_UINT64X2 => {
            v.op = OP_ARM64_VMOV_DEXTR
            return true
        }
        OP_GET_ELEM_UINT8X16 => {
            v.op = OP_ARM64_VMOV_BEXTR
            return true
        }
        OP_GREATER_EQUAL_FLOAT32X4 => {
            v.op = OP_ARM64_VFCMGE4_S
            return true
        }
        OP_GREATER_EQUAL_FLOAT64X2 => {
            v.op = OP_ARM64_VFCMGE2_D
            return true
        }
        OP_GREATER_EQUAL_INT16X8 => {
            v.op = OP_ARM64_VCMGE8_H
            return true
        }
        OP_GREATER_EQUAL_INT32X4 => {
            v.op = OP_ARM64_VCMGE4_S
            return true
        }
        OP_GREATER_EQUAL_INT64X2 => {
            v.op = OP_ARM64_VCMGE2_D
            return true
        }
        OP_GREATER_EQUAL_INT8X16 => {
            v.op = OP_ARM64_VCMGE16_B
            return true
        }
        OP_GREATER_EQUAL_UINT16X8 => {
            v.op = OP_ARM64_VCMHS8_H
            return true
        }
        OP_GREATER_EQUAL_UINT32X4 => {
            v.op = OP_ARM64_VCMHS4_S
            return true
        }
        OP_GREATER_EQUAL_UINT64X2 => {
            v.op = OP_ARM64_VCMHS2_D
            return true
        }
        OP_GREATER_EQUAL_UINT8X16 => {
            v.op = OP_ARM64_VCMHS16_B
            return true
        }
        OP_GREATER_FLOAT32X4 => {
            v.op = OP_ARM64_VFCMGT4_S
            return true
        }
        OP_GREATER_FLOAT64X2 => {
            v.op = OP_ARM64_VFCMGT2_D
            return true
        }
        OP_GREATER_INT16X8 => {
            v.op = OP_ARM64_VCMGT8_H
            return true
        }
        OP_GREATER_INT32X4 => {
            v.op = OP_ARM64_VCMGT4_S
            return true
        }
        OP_GREATER_INT64X2 => {
            v.op = OP_ARM64_VCMGT2_D
            return true
        }
        OP_GREATER_INT8X16 => {
            v.op = OP_ARM64_VCMGT16_B
            return true
        }
        OP_GREATER_UINT16X8 => {
            v.op = OP_ARM64_VCMHI8_H
            return true
        }
        OP_GREATER_UINT32X4 => {
            v.op = OP_ARM64_VCMHI4_S
            return true
        }
        OP_GREATER_UINT64X2 => {
            v.op = OP_ARM64_VCMHI2_D
            return true
        }
        OP_GREATER_UINT8X16 => {
            v.op = OP_ARM64_VCMHI16_B
            return true
        }
        OP_HMUL32 => {
            return rewrite_value_arm64_op_hmul32(v)
        }
        OP_HMUL32U => {
            return rewrite_value_arm64_op_hmul32u(v)
        }
        OP_HMUL64 => {
            v.op = OP_ARM64_MULH
            return true
        }
        OP_HMUL64U => {
            v.op = OP_ARM64_UMULH
            return true
        }
        OP_INTER_CALL => {
            v.op = OP_ARM64_CAL_LINTER
            return true
        }
        OP_INTERLEAVE_EVEN_INT16X8 => {
            v.op = OP_ARM64_VTRN18_H
            return true
        }
        OP_INTERLEAVE_EVEN_INT32X4 => {
            v.op = OP_ARM64_VTRN14_S
            return true
        }
        OP_INTERLEAVE_EVEN_INT64X2 => {
            v.op = OP_ARM64_VTRN12_D
            return true
        }
        OP_INTERLEAVE_EVEN_INT8X16 => {
            v.op = OP_ARM64_VTRN116_B
            return true
        }
        OP_INTERLEAVE_EVEN_UINT16X8 => {
            v.op = OP_ARM64_VTRN18_H
            return true
        }
        OP_INTERLEAVE_EVEN_UINT32X4 => {
            v.op = OP_ARM64_VTRN14_S
            return true
        }
        OP_INTERLEAVE_EVEN_UINT64X2 => {
            v.op = OP_ARM64_VTRN12_D
            return true
        }
        OP_INTERLEAVE_EVEN_UINT8X16 => {
            v.op = OP_ARM64_VTRN116_B
            return true
        }
        OP_INTERLEAVE_HI_INT16X8 => {
            v.op = OP_ARM64_VZIP28_H
            return true
        }
        OP_INTERLEAVE_HI_INT32X4 => {
            v.op = OP_ARM64_VZIP24_S
            return true
        }
        OP_INTERLEAVE_HI_INT64X2 => {
            v.op = OP_ARM64_VZIP22_D
            return true
        }
        OP_INTERLEAVE_HI_INT8X16 => {
            v.op = OP_ARM64_VZIP216_B
            return true
        }
        OP_INTERLEAVE_HI_UINT16X8 => {
            v.op = OP_ARM64_VZIP28_H
            return true
        }
        OP_INTERLEAVE_HI_UINT32X4 => {
            v.op = OP_ARM64_VZIP24_S
            return true
        }
        OP_INTERLEAVE_HI_UINT64X2 => {
            v.op = OP_ARM64_VZIP22_D
            return true
        }
        OP_INTERLEAVE_HI_UINT8X16 => {
            v.op = OP_ARM64_VZIP216_B
            return true
        }
        OP_INTERLEAVE_LO_INT16X8 => {
            v.op = OP_ARM64_VZIP18_H
            return true
        }
        OP_INTERLEAVE_LO_INT32X4 => {
            v.op = OP_ARM64_VZIP14_S
            return true
        }
        OP_INTERLEAVE_LO_INT64X2 => {
            v.op = OP_ARM64_VZIP12_D
            return true
        }
        OP_INTERLEAVE_LO_INT8X16 => {
            v.op = OP_ARM64_VZIP116_B
            return true
        }
        OP_INTERLEAVE_LO_UINT16X8 => {
            v.op = OP_ARM64_VZIP18_H
            return true
        }
        OP_INTERLEAVE_LO_UINT32X4 => {
            v.op = OP_ARM64_VZIP14_S
            return true
        }
        OP_INTERLEAVE_LO_UINT64X2 => {
            v.op = OP_ARM64_VZIP12_D
            return true
        }
        OP_INTERLEAVE_LO_UINT8X16 => {
            v.op = OP_ARM64_VZIP116_B
            return true
        }
        OP_INTERLEAVE_ODD_INT16X8 => {
            v.op = OP_ARM64_VTRN28_H
            return true
        }
        OP_INTERLEAVE_ODD_INT32X4 => {
            v.op = OP_ARM64_VTRN24_S
            return true
        }
        OP_INTERLEAVE_ODD_INT64X2 => {
            v.op = OP_ARM64_VTRN22_D
            return true
        }
        OP_INTERLEAVE_ODD_INT8X16 => {
            v.op = OP_ARM64_VTRN216_B
            return true
        }
        OP_INTERLEAVE_ODD_UINT16X8 => {
            v.op = OP_ARM64_VTRN28_H
            return true
        }
        OP_INTERLEAVE_ODD_UINT32X4 => {
            v.op = OP_ARM64_VTRN24_S
            return true
        }
        OP_INTERLEAVE_ODD_UINT64X2 => {
            v.op = OP_ARM64_VTRN22_D
            return true
        }
        OP_INTERLEAVE_ODD_UINT8X16 => {
            v.op = OP_ARM64_VTRN216_B
            return true
        }
        OP_IS_IN_BOUNDS => {
            return rewrite_value_arm64_op_is_in_bounds(v)
        }
        OP_IS_NON_NIL => {
            return rewrite_value_arm64_op_is_non_nil(v)
        }
        OP_IS_SLICE_IN_BOUNDS => {
            return rewrite_value_arm64_op_is_slice_in_bounds(v)
        }
        OP_LEADING_SIGN_BITS_INT16X8 => {
            v.op = OP_ARM64_VCLS8_H
            return true
        }
        OP_LEADING_SIGN_BITS_INT32X4 => {
            v.op = OP_ARM64_VCLS4_S
            return true
        }
        OP_LEADING_SIGN_BITS_INT8X16 => {
            v.op = OP_ARM64_VCLS16_B
            return true
        }
        OP_LEADING_SIGN_BITS_UINT16X8 => {
            v.op = OP_ARM64_VCLS8_H
            return true
        }
        OP_LEADING_SIGN_BITS_UINT32X4 => {
            v.op = OP_ARM64_VCLS4_S
            return true
        }
        OP_LEADING_SIGN_BITS_UINT8X16 => {
            v.op = OP_ARM64_VCLS16_B
            return true
        }
        OP_LEADING_ZEROS_INT16X8 => {
            v.op = OP_ARM64_VCLZ8_H
            return true
        }
        OP_LEADING_ZEROS_INT32X4 => {
            v.op = OP_ARM64_VCLZ4_S
            return true
        }
        OP_LEADING_ZEROS_INT8X16 => {
            v.op = OP_ARM64_VCLZ16_B
            return true
        }
        OP_LEADING_ZEROS_UINT16X8 => {
            v.op = OP_ARM64_VCLZ8_H
            return true
        }
        OP_LEADING_ZEROS_UINT32X4 => {
            v.op = OP_ARM64_VCLZ4_S
            return true
        }
        OP_LEADING_ZEROS_UINT8X16 => {
            v.op = OP_ARM64_VCLZ16_B
            return true
        }
        OP_LEQ16 => {
            return rewrite_value_arm64_op_leq16(v)
        }
        OP_LEQ16_U => {
            return rewrite_value_arm64_op_leq16_u(v)
        }
        OP_LEQ32 => {
            return rewrite_value_arm64_op_leq32(v)
        }
        OP_LEQ32_F => {
            return rewrite_value_arm64_op_leq32_f(v)
        }
        OP_LEQ32_U => {
            return rewrite_value_arm64_op_leq32_u(v)
        }
        OP_LEQ64 => {
            return rewrite_value_arm64_op_leq64(v)
        }
        OP_LEQ64_F => {
            return rewrite_value_arm64_op_leq64_f(v)
        }
        OP_LEQ64_U => {
            return rewrite_value_arm64_op_leq64_u(v)
        }
        OP_LEQ8 => {
            return rewrite_value_arm64_op_leq8(v)
        }
        OP_LEQ8_U => {
            return rewrite_value_arm64_op_leq8_u(v)
        }
        OP_LESS16 => {
            return rewrite_value_arm64_op_less16(v)
        }
        OP_LESS16_U => {
            return rewrite_value_arm64_op_less16_u(v)
        }
        OP_LESS32 => {
            return rewrite_value_arm64_op_less32(v)
        }
        OP_LESS32_F => {
            return rewrite_value_arm64_op_less32_f(v)
        }
        OP_LESS32_U => {
            return rewrite_value_arm64_op_less32_u(v)
        }
        OP_LESS64 => {
            return rewrite_value_arm64_op_less64(v)
        }
        OP_LESS64_F => {
            return rewrite_value_arm64_op_less64_f(v)
        }
        OP_LESS64_U => {
            return rewrite_value_arm64_op_less64_u(v)
        }
        OP_LESS8 => {
            return rewrite_value_arm64_op_less8(v)
        }
        OP_LESS8_U => {
            return rewrite_value_arm64_op_less8_u(v)
        }
        OP_LOAD => {
            return rewrite_value_arm64_op_load(v)
        }
        OP_LOCAL_ADDR => {
            return rewrite_value_arm64_op_local_addr(v)
        }
        OP_LOOKUP_OR_ZERO_INT8X16 => {
            v.op = OP_ARM64_VTBL16_B
            return true
        }
        OP_LOOKUP_OR_ZERO_UINT8X16 => {
            v.op = OP_ARM64_VTBL16_B
            return true
        }
        OP_LSH16X16 => {
            v.op = OP_LSH64X16
            return true
        }
        OP_LSH16X32 => {
            v.op = OP_LSH64X32
            return true
        }
        OP_LSH16X64 => {
            v.op = OP_LSH64X64
            return true
        }
        OP_LSH16X8 => {
            v.op = OP_LSH64X8
            return true
        }
        OP_LSH32X16 => {
            v.op = OP_LSH64X16
            return true
        }
        OP_LSH32X32 => {
            v.op = OP_LSH64X32
            return true
        }
        OP_LSH32X64 => {
            v.op = OP_LSH64X64
            return true
        }
        OP_LSH32X8 => {
            v.op = OP_LSH64X8
            return true
        }
        OP_LSH64X16 => {
            return rewrite_value_arm64_op_lsh64x16(v)
        }
        OP_LSH64X32 => {
            return rewrite_value_arm64_op_lsh64x32(v)
        }
        OP_LSH64X64 => {
            return rewrite_value_arm64_op_lsh64x64(v)
        }
        OP_LSH64X8 => {
            return rewrite_value_arm64_op_lsh64x8(v)
        }
        OP_LSH8X16 => {
            v.op = OP_LSH64X16
            return true
        }
        OP_LSH8X32 => {
            v.op = OP_LSH64X32
            return true
        }
        OP_LSH8X64 => {
            v.op = OP_LSH64X64
            return true
        }
        OP_LSH8X8 => {
            v.op = OP_LSH64X8
            return true
        }
        OP_MAX32_F => {
            v.op = OP_ARM64_FMAXS
            return true
        }
        OP_MAX64_F => {
            v.op = OP_ARM64_FMAXD
            return true
        }
        OP_MAX_FLOAT32X4 => {
            v.op = OP_ARM64_VFMAX4_S
            return true
        }
        OP_MAX_FLOAT64X2 => {
            v.op = OP_ARM64_VFMAX2_D
            return true
        }
        OP_MAX_INT16X8 => {
            v.op = OP_ARM64_VSMAX8_H
            return true
        }
        OP_MAX_INT32X4 => {
            v.op = OP_ARM64_VSMAX4_S
            return true
        }
        OP_MAX_INT8X16 => {
            v.op = OP_ARM64_VSMAX16_B
            return true
        }
        OP_MAX_UINT16X8 => {
            v.op = OP_ARM64_VUMAX8_H
            return true
        }
        OP_MAX_UINT32X4 => {
            v.op = OP_ARM64_VUMAX4_S
            return true
        }
        OP_MAX_UINT8X16 => {
            v.op = OP_ARM64_VUMAX16_B
            return true
        }
        OP_MEM_EQ => {
            v.op = OP_ARM64_LOWERED_MEM_EQ
            return true
        }
        OP_MIN32_F => {
            v.op = OP_ARM64_FMINS
            return true
        }
        OP_MIN64_F => {
            v.op = OP_ARM64_FMIND
            return true
        }
        OP_MIN_FLOAT32X4 => {
            v.op = OP_ARM64_VFMIN4_S
            return true
        }
        OP_MIN_FLOAT64X2 => {
            v.op = OP_ARM64_VFMIN2_D
            return true
        }
        OP_MIN_INT16X8 => {
            v.op = OP_ARM64_VSMIN8_H
            return true
        }
        OP_MIN_INT32X4 => {
            v.op = OP_ARM64_VSMIN4_S
            return true
        }
        OP_MIN_INT8X16 => {
            v.op = OP_ARM64_VSMIN16_B
            return true
        }
        OP_MIN_UINT16X8 => {
            v.op = OP_ARM64_VUMIN8_H
            return true
        }
        OP_MIN_UINT32X4 => {
            v.op = OP_ARM64_VUMIN4_S
            return true
        }
        OP_MIN_UINT8X16 => {
            v.op = OP_ARM64_VUMIN16_B
            return true
        }
        OP_MOD16 => {
            return rewrite_value_arm64_op_mod16(v)
        }
        OP_MOD16U => {
            return rewrite_value_arm64_op_mod16u(v)
        }
        OP_MOD32 => {
            return rewrite_value_arm64_op_mod32(v)
        }
        OP_MOD32U => {
            v.op = OP_ARM64_UMODW
            return true
        }
        OP_MOD64 => {
            return rewrite_value_arm64_op_mod64(v)
        }
        OP_MOD64U => {
            v.op = OP_ARM64_UMOD
            return true
        }
        OP_MOD8 => {
            return rewrite_value_arm64_op_mod8(v)
        }
        OP_MOD8U => {
            return rewrite_value_arm64_op_mod8u(v)
        }
        OP_MOVE => {
            return rewrite_value_arm64_op_move(v)
        }
        OP_MUL16 => {
            v.op = OP_ARM64_MULW
            return true
        }
        OP_MUL32 => {
            v.op = OP_ARM64_MULW
            return true
        }
        OP_MUL32_F => {
            v.op = OP_ARM64_FMULS
            return true
        }
        OP_MUL64 => {
            v.op = OP_ARM64_MUL
            return true
        }
        OP_MUL64_F => {
            v.op = OP_ARM64_FMULD
            return true
        }
        OP_MUL8 => {
            v.op = OP_ARM64_MULW
            return true
        }
        OP_MUL_ADD_FLOAT32X4 => {
            return rewrite_value_arm64_op_mul_add_float32x4(v)
        }
        OP_MUL_ADD_FLOAT64X2 => {
            return rewrite_value_arm64_op_mul_add_float64x2(v)
        }
        OP_MUL_ADD_INT16X8 => {
            return rewrite_value_arm64_op_mul_add_int16x8(v)
        }
        OP_MUL_ADD_INT32X4 => {
            return rewrite_value_arm64_op_mul_add_int32x4(v)
        }
        OP_MUL_ADD_INT8X16 => {
            return rewrite_value_arm64_op_mul_add_int8x16(v)
        }
        OP_MUL_ADD_UINT16X8 => {
            return rewrite_value_arm64_op_mul_add_uint16x8(v)
        }
        OP_MUL_ADD_UINT32X4 => {
            return rewrite_value_arm64_op_mul_add_uint32x4(v)
        }
        OP_MUL_ADD_UINT8X16 => {
            return rewrite_value_arm64_op_mul_add_uint8x16(v)
        }
        OP_MUL_FLOAT32X4 => {
            v.op = OP_ARM64_VFMUL4_S
            return true
        }
        OP_MUL_FLOAT64X2 => {
            v.op = OP_ARM64_VFMUL2_D
            return true
        }
        OP_MUL_INT16X8 => {
            v.op = OP_ARM64_VMUL8_H
            return true
        }
        OP_MUL_INT32X4 => {
            v.op = OP_ARM64_VMUL4_S
            return true
        }
        OP_MUL_INT8X16 => {
            v.op = OP_ARM64_VMUL16_B
            return true
        }
        OP_MUL_UINT16X8 => {
            v.op = OP_ARM64_VMUL8_H
            return true
        }
        OP_MUL_UINT32X4 => {
            v.op = OP_ARM64_VMUL4_S
            return true
        }
        OP_MUL_UINT8X16 => {
            v.op = OP_ARM64_VMUL16_B
            return true
        }
        OP_MUL_WIDEN_LO_INT16X8 => {
            v.op = OP_ARM64_VSMULL8_H
            return true
        }
        OP_MUL_WIDEN_LO_INT32X4 => {
            v.op = OP_ARM64_VSMULL4_S
            return true
        }
        OP_MUL_WIDEN_LO_INT8X16 => {
            v.op = OP_ARM64_VSMULL16_B
            return true
        }
        OP_MUL_WIDEN_LO_UINT16X8 => {
            v.op = OP_ARM64_VUMULL8_H
            return true
        }
        OP_MUL_WIDEN_LO_UINT32X4 => {
            v.op = OP_ARM64_VUMULL4_S
            return true
        }
        OP_MUL_WIDEN_LO_UINT8X16 => {
            v.op = OP_ARM64_VUMULL16_B
            return true
        }
        OP_NEG16 => {
            v.op = OP_ARM64_NEG
            return true
        }
        OP_NEG32 => {
            v.op = OP_ARM64_NEG
            return true
        }
        OP_NEG32_F => {
            v.op = OP_ARM64_FNEGS
            return true
        }
        OP_NEG64 => {
            v.op = OP_ARM64_NEG
            return true
        }
        OP_NEG64_F => {
            v.op = OP_ARM64_FNEGD
            return true
        }
        OP_NEG8 => {
            v.op = OP_ARM64_NEG
            return true
        }
        OP_NEG_FLOAT32X4 => {
            v.op = OP_ARM64_VFNEG4_S
            return true
        }
        OP_NEG_FLOAT64X2 => {
            v.op = OP_ARM64_VFNEG2_D
            return true
        }
        OP_NEG_INT16X8 => {
            v.op = OP_ARM64_VNEG8_H
            return true
        }
        OP_NEG_INT32X4 => {
            v.op = OP_ARM64_VNEG4_S
            return true
        }
        OP_NEG_INT64X2 => {
            v.op = OP_ARM64_VNEG2_D
            return true
        }
        OP_NEG_INT8X16 => {
            v.op = OP_ARM64_VNEG16_B
            return true
        }
        OP_NEQ16 => {
            return rewrite_value_arm64_op_neq16(v)
        }
        OP_NEQ32 => {
            return rewrite_value_arm64_op_neq32(v)
        }
        OP_NEQ32_F => {
            return rewrite_value_arm64_op_neq32_f(v)
        }
        OP_NEQ64 => {
            return rewrite_value_arm64_op_neq64(v)
        }
        OP_NEQ64_F => {
            return rewrite_value_arm64_op_neq64_f(v)
        }
        OP_NEQ8 => {
            return rewrite_value_arm64_op_neq8(v)
        }
        OP_NEQ_B => {
            v.op = OP_ARM64_XOR
            return true
        }
        OP_NEQ_PTR => {
            return rewrite_value_arm64_op_neq_ptr(v)
        }
        OP_NIL_CHECK => {
            v.op = OP_ARM64_LOWERED_NIL_CHECK
            return true
        }
        OP_NOT => {
            return rewrite_value_arm64_op_not(v)
        }
        OP_NOT_INT16X8 => {
            v.op = OP_ARM64_VNOT16_B
            return true
        }
        OP_NOT_INT32X4 => {
            v.op = OP_ARM64_VNOT16_B
            return true
        }
        OP_NOT_INT64X2 => {
            v.op = OP_ARM64_VNOT16_B
            return true
        }
        OP_NOT_INT8X16 => {
            v.op = OP_ARM64_VNOT16_B
            return true
        }
        OP_NOT_UINT16X8 => {
            v.op = OP_ARM64_VNOT16_B
            return true
        }
        OP_NOT_UINT32X4 => {
            v.op = OP_ARM64_VNOT16_B
            return true
        }
        OP_NOT_UINT64X2 => {
            v.op = OP_ARM64_VNOT16_B
            return true
        }
        OP_NOT_UINT8X16 => {
            v.op = OP_ARM64_VNOT16_B
            return true
        }
        OP_OFF_PTR => {
            return rewrite_value_arm64_op_off_ptr(v)
        }
        OP_ONES_COUNT_INT8X16 => {
            v.op = OP_ARM64_VCNT16_B
            return true
        }
        OP_ONES_COUNT_UINT8X16 => {
            v.op = OP_ARM64_VCNT16_B
            return true
        }
        OP_OR16 => {
            v.op = OP_ARM64_OR
            return true
        }
        OP_OR32 => {
            v.op = OP_ARM64_OR
            return true
        }
        OP_OR64 => {
            v.op = OP_ARM64_OR
            return true
        }
        OP_OR8 => {
            v.op = OP_ARM64_OR
            return true
        }
        OP_OR_B => {
            v.op = OP_ARM64_OR
            return true
        }
        OP_OR_INT16X8 => {
            v.op = OP_ARM64_VORR16_B
            return true
        }
        OP_OR_INT32X4 => {
            v.op = OP_ARM64_VORR16_B
            return true
        }
        OP_OR_INT64X2 => {
            v.op = OP_ARM64_VORR16_B
            return true
        }
        OP_OR_INT8X16 => {
            v.op = OP_ARM64_VORR16_B
            return true
        }
        OP_OR_NOT_INT16X8 => {
            v.op = OP_ARM64_VORN16_B
            return true
        }
        OP_OR_NOT_INT32X4 => {
            v.op = OP_ARM64_VORN16_B
            return true
        }
        OP_OR_NOT_INT64X2 => {
            v.op = OP_ARM64_VORN16_B
            return true
        }
        OP_OR_NOT_INT8X16 => {
            v.op = OP_ARM64_VORN16_B
            return true
        }
        OP_OR_NOT_UINT16X8 => {
            v.op = OP_ARM64_VORN16_B
            return true
        }
        OP_OR_NOT_UINT32X4 => {
            v.op = OP_ARM64_VORN16_B
            return true
        }
        OP_OR_NOT_UINT64X2 => {
            v.op = OP_ARM64_VORN16_B
            return true
        }
        OP_OR_NOT_UINT8X16 => {
            v.op = OP_ARM64_VORN16_B
            return true
        }
        OP_OR_UINT16X8 => {
            v.op = OP_ARM64_VORR16_B
            return true
        }
        OP_OR_UINT32X4 => {
            v.op = OP_ARM64_VORR16_B
            return true
        }
        OP_OR_UINT64X2 => {
            v.op = OP_ARM64_VORR16_B
            return true
        }
        OP_OR_UINT8X16 => {
            v.op = OP_ARM64_VORR16_B
            return true
        }
        OP_PANIC_BOUNDS => {
            v.op = OP_ARM64_LOWERED_PANIC_BOUNDS_RR
            return true
        }
        OP_POP_COUNT16 => {
            return rewrite_value_arm64_op_pop_count16(v)
        }
        OP_POP_COUNT32 => {
            return rewrite_value_arm64_op_pop_count32(v)
        }
        OP_POP_COUNT64 => {
            return rewrite_value_arm64_op_pop_count64(v)
        }
        OP_PREFETCH_CACHE => {
            return rewrite_value_arm64_op_prefetch_cache(v)
        }
        OP_PREFETCH_CACHE_STREAMED => {
            return rewrite_value_arm64_op_prefetch_cache_streamed(v)
        }
        OP_PUB_BARRIER => {
            return rewrite_value_arm64_op_pub_barrier(v)
        }
        OP_ROTATE_LEFT16 => {
            return rewrite_value_arm64_op_rotate_left16(v)
        }
        OP_ROTATE_LEFT32 => {
            return rewrite_value_arm64_op_rotate_left32(v)
        }
        OP_ROTATE_LEFT64 => {
            return rewrite_value_arm64_op_rotate_left64(v)
        }
        OP_ROTATE_LEFT8 => {
            return rewrite_value_arm64_op_rotate_left8(v)
        }
        OP_ROUND => {
            v.op = OP_ARM64_FRINTAD
            return true
        }
        OP_ROUND32_F => {
            v.op = OP_ARM64_LOWERED_ROUND32_F
            return true
        }
        OP_ROUND64_F => {
            v.op = OP_ARM64_LOWERED_ROUND64_F
            return true
        }
        OP_ROUND_FLOAT32X4 => {
            v.op = OP_ARM64_VFRINTN4_S
            return true
        }
        OP_ROUND_FLOAT64X2 => {
            v.op = OP_ARM64_VFRINTN2_D
            return true
        }
        OP_ROUND_TO_EVEN => {
            v.op = OP_ARM64_FRINTND
            return true
        }
        OP_RSH16_UX16 => {
            return rewrite_value_arm64_op_rsh16_ux16(v)
        }
        OP_RSH16_UX32 => {
            return rewrite_value_arm64_op_rsh16_ux32(v)
        }
        OP_RSH16_UX64 => {
            return rewrite_value_arm64_op_rsh16_ux64(v)
        }
        OP_RSH16_UX8 => {
            return rewrite_value_arm64_op_rsh16_ux8(v)
        }
        OP_RSH16X16 => {
            return rewrite_value_arm64_op_rsh16x16(v)
        }
        OP_RSH16X32 => {
            return rewrite_value_arm64_op_rsh16x32(v)
        }
        OP_RSH16X64 => {
            return rewrite_value_arm64_op_rsh16x64(v)
        }
        OP_RSH16X8 => {
            return rewrite_value_arm64_op_rsh16x8(v)
        }
        OP_RSH32_UX16 => {
            return rewrite_value_arm64_op_rsh32_ux16(v)
        }
        OP_RSH32_UX32 => {
            return rewrite_value_arm64_op_rsh32_ux32(v)
        }
        OP_RSH32_UX64 => {
            return rewrite_value_arm64_op_rsh32_ux64(v)
        }
        OP_RSH32_UX8 => {
            return rewrite_value_arm64_op_rsh32_ux8(v)
        }
        OP_RSH32X16 => {
            return rewrite_value_arm64_op_rsh32x16(v)
        }
        OP_RSH32X32 => {
            return rewrite_value_arm64_op_rsh32x32(v)
        }
        OP_RSH32X64 => {
            return rewrite_value_arm64_op_rsh32x64(v)
        }
        OP_RSH32X8 => {
            return rewrite_value_arm64_op_rsh32x8(v)
        }
        OP_RSH64_UX16 => {
            return rewrite_value_arm64_op_rsh64_ux16(v)
        }
        OP_RSH64_UX32 => {
            return rewrite_value_arm64_op_rsh64_ux32(v)
        }
        OP_RSH64_UX64 => {
            return rewrite_value_arm64_op_rsh64_ux64(v)
        }
        OP_RSH64_UX8 => {
            return rewrite_value_arm64_op_rsh64_ux8(v)
        }
        OP_RSH64X16 => {
            return rewrite_value_arm64_op_rsh64x16(v)
        }
        OP_RSH64X32 => {
            return rewrite_value_arm64_op_rsh64x32(v)
        }
        OP_RSH64X64 => {
            return rewrite_value_arm64_op_rsh64x64(v)
        }
        OP_RSH64X8 => {
            return rewrite_value_arm64_op_rsh64x8(v)
        }
        OP_RSH8_UX16 => {
            return rewrite_value_arm64_op_rsh8_ux16(v)
        }
        OP_RSH8_UX32 => {
            return rewrite_value_arm64_op_rsh8_ux32(v)
        }
        OP_RSH8_UX64 => {
            return rewrite_value_arm64_op_rsh8_ux64(v)
        }
        OP_RSH8_UX8 => {
            return rewrite_value_arm64_op_rsh8_ux8(v)
        }
        OP_RSH8X16 => {
            return rewrite_value_arm64_op_rsh8x16(v)
        }
        OP_RSH8X32 => {
            return rewrite_value_arm64_op_rsh8x32(v)
        }
        OP_RSH8X64 => {
            return rewrite_value_arm64_op_rsh8x64(v)
        }
        OP_RSH8X8 => {
            return rewrite_value_arm64_op_rsh8x8(v)
        }
        OP_SATURATE_TO_INT16_INT32X4 => {
            v.op = OP_ARM64_VSQXTN4_S
            return true
        }
        OP_SATURATE_TO_INT32_INT64X2 => {
            v.op = OP_ARM64_VSQXTN2_D
            return true
        }
        OP_SATURATE_TO_INT8_INT16X8 => {
            v.op = OP_ARM64_VSQXTN8_H
            return true
        }
        OP_SATURATE_TO_UINT16_INT32X4 => {
            v.op = OP_ARM64_VSQXTUN4_S
            return true
        }
        OP_SATURATE_TO_UINT16_UINT32X4 => {
            v.op = OP_ARM64_VUQXTN4_S
            return true
        }
        OP_SATURATE_TO_UINT32_INT64X2 => {
            v.op = OP_ARM64_VSQXTUN2_D
            return true
        }
        OP_SATURATE_TO_UINT32_UINT64X2 => {
            v.op = OP_ARM64_VUQXTN2_D
            return true
        }
        OP_SATURATE_TO_UINT8_INT16X8 => {
            v.op = OP_ARM64_VSQXTUN8_H
            return true
        }
        OP_SATURATE_TO_UINT8_UINT16X8 => {
            v.op = OP_ARM64_VUQXTN8_H
            return true
        }
        OP_SELECT0 => {
            return rewrite_value_arm64_op_select0(v)
        }
        OP_SELECT1 => {
            return rewrite_value_arm64_op_select1(v)
        }
        OP_SELECT_N => {
            return rewrite_value_arm64_op_select_n(v)
        }
        OP_SET_ELEM_FLOAT32X4 => {
            v.op = OP_ARM64_VMOV_SINS0
            return true
        }
        OP_SET_ELEM_FLOAT64X2 => {
            v.op = OP_ARM64_VMOV_DINS0
            return true
        }
        OP_SET_ELEM_INT16X8 => {
            v.op = OP_ARM64_VMOV_HINS
            return true
        }
        OP_SET_ELEM_INT32X4 => {
            v.op = OP_ARM64_VMOV_SINS
            return true
        }
        OP_SET_ELEM_INT64X2 => {
            v.op = OP_ARM64_VMOV_DINS
            return true
        }
        OP_SET_ELEM_INT8X16 => {
            v.op = OP_ARM64_VMOV_BINS
            return true
        }
        OP_SET_ELEM_UINT16X8 => {
            v.op = OP_ARM64_VMOV_HINS
            return true
        }
        OP_SET_ELEM_UINT32X4 => {
            v.op = OP_ARM64_VMOV_SINS
            return true
        }
        OP_SET_ELEM_UINT64X2 => {
            v.op = OP_ARM64_VMOV_DINS
            return true
        }
        OP_SET_ELEM_UINT8X16 => {
            v.op = OP_ARM64_VMOV_BINS
            return true
        }
        OP_SHIFT_ALL_LEFT_INT16X8 => {
            return rewrite_value_arm64_op_shift_all_left_int16x8(v)
        }
        OP_SHIFT_ALL_LEFT_INT32X4 => {
            return rewrite_value_arm64_op_shift_all_left_int32x4(v)
        }
        OP_SHIFT_ALL_LEFT_INT64X2 => {
            return rewrite_value_arm64_op_shift_all_left_int64x2(v)
        }
        OP_SHIFT_ALL_LEFT_INT8X16 => {
            return rewrite_value_arm64_op_shift_all_left_int8x16(v)
        }
        OP_SHIFT_ALL_LEFT_UINT16X8 => {
            return rewrite_value_arm64_op_shift_all_left_uint16x8(v)
        }
        OP_SHIFT_ALL_LEFT_UINT32X4 => {
            return rewrite_value_arm64_op_shift_all_left_uint32x4(v)
        }
        OP_SHIFT_ALL_LEFT_UINT64X2 => {
            return rewrite_value_arm64_op_shift_all_left_uint64x2(v)
        }
        OP_SHIFT_ALL_LEFT_UINT8X16 => {
            return rewrite_value_arm64_op_shift_all_left_uint8x16(v)
        }
        OP_SHIFT_ALL_RIGHT_INT16X8 => {
            return rewrite_value_arm64_op_shift_all_right_int16x8(v)
        }
        OP_SHIFT_ALL_RIGHT_INT32X4 => {
            return rewrite_value_arm64_op_shift_all_right_int32x4(v)
        }
        OP_SHIFT_ALL_RIGHT_INT64X2 => {
            return rewrite_value_arm64_op_shift_all_right_int64x2(v)
        }
        OP_SHIFT_ALL_RIGHT_INT8X16 => {
            return rewrite_value_arm64_op_shift_all_right_int8x16(v)
        }
        OP_SHIFT_ALL_RIGHT_UINT16X8 => {
            return rewrite_value_arm64_op_shift_all_right_uint16x8(v)
        }
        OP_SHIFT_ALL_RIGHT_UINT32X4 => {
            return rewrite_value_arm64_op_shift_all_right_uint32x4(v)
        }
        OP_SHIFT_ALL_RIGHT_UINT64X2 => {
            return rewrite_value_arm64_op_shift_all_right_uint64x2(v)
        }
        OP_SHIFT_ALL_RIGHT_UINT8X16 => {
            return rewrite_value_arm64_op_shift_all_right_uint8x16(v)
        }
        OP_SHIFT_INT16X8 => {
            v.op = OP_ARM64_VSSHL8_H
            return true
        }
        OP_SHIFT_INT32X4 => {
            v.op = OP_ARM64_VSSHL4_S
            return true
        }
        OP_SHIFT_INT64X2 => {
            v.op = OP_ARM64_VSSHL2_D
            return true
        }
        OP_SHIFT_INT8X16 => {
            v.op = OP_ARM64_VSSHL16_B
            return true
        }
        OP_SHIFT_SATURATED_INT16X8 => {
            v.op = OP_ARM64_VSQSHL8_H
            return true
        }
        OP_SHIFT_SATURATED_INT32X4 => {
            v.op = OP_ARM64_VSQSHL4_S
            return true
        }
        OP_SHIFT_SATURATED_INT64X2 => {
            v.op = OP_ARM64_VSQSHL2_D
            return true
        }
        OP_SHIFT_SATURATED_INT8X16 => {
            v.op = OP_ARM64_VSQSHL16_B
            return true
        }
        OP_SHIFT_SATURATED_UINT16X8 => {
            v.op = OP_ARM64_VUQSHL8_H
            return true
        }
        OP_SHIFT_SATURATED_UINT32X4 => {
            v.op = OP_ARM64_VUQSHL4_S
            return true
        }
        OP_SHIFT_SATURATED_UINT64X2 => {
            v.op = OP_ARM64_VUQSHL2_D
            return true
        }
        OP_SHIFT_SATURATED_UINT8X16 => {
            v.op = OP_ARM64_VUQSHL16_B
            return true
        }
        OP_SHIFT_UINT16X8 => {
            v.op = OP_ARM64_VUSHL8_H
            return true
        }
        OP_SHIFT_UINT32X4 => {
            v.op = OP_ARM64_VUSHL4_S
            return true
        }
        OP_SHIFT_UINT64X2 => {
            v.op = OP_ARM64_VUSHL2_D
            return true
        }
        OP_SHIFT_UINT8X16 => {
            v.op = OP_ARM64_VUSHL16_B
            return true
        }
        OP_SIGN_EXT16TO32 => {
            v.op = OP_ARM64_MOV_HREG
            return true
        }
        OP_SIGN_EXT16TO64 => {
            v.op = OP_ARM64_MOV_HREG
            return true
        }
        OP_SIGN_EXT32TO64 => {
            v.op = OP_ARM64_MOV_WREG
            return true
        }
        OP_SIGN_EXT8TO16 => {
            v.op = OP_ARM64_MOV_BREG
            return true
        }
        OP_SIGN_EXT8TO32 => {
            v.op = OP_ARM64_MOV_BREG
            return true
        }
        OP_SIGN_EXT8TO64 => {
            v.op = OP_ARM64_MOV_BREG
            return true
        }
        OP_SLICEMASK => {
            return rewrite_value_arm64_op_slicemask(v)
        }
        OP_SQRT => {
            v.op = OP_ARM64_FSQRTD
            return true
        }
        OP_SQRT32 => {
            v.op = OP_ARM64_FSQRTS
            return true
        }
        OP_SQRT_FLOAT32X4 => {
            v.op = OP_ARM64_VFSQRT4_S
            return true
        }
        OP_SQRT_FLOAT64X2 => {
            v.op = OP_ARM64_VFSQRT2_D
            return true
        }
        OP_STATIC_CALL => {
            v.op = OP_ARM64_CAL_LSTATIC
            return true
        }
        OP_STORE => {
            return rewrite_value_arm64_op_store(v)
        }
        OP_SUB16 => {
            v.op = OP_ARM64_SUB
            return true
        }
        OP_SUB32 => {
            v.op = OP_ARM64_SUB
            return true
        }
        OP_SUB32_F => {
            v.op = OP_ARM64_FSUBS
            return true
        }
        OP_SUB64 => {
            v.op = OP_ARM64_SUB
            return true
        }
        OP_SUB64_F => {
            v.op = OP_ARM64_FSUBD
            return true
        }
        OP_SUB8 => {
            v.op = OP_ARM64_SUB
            return true
        }
        OP_SUB_FLOAT32X4 => {
            v.op = OP_ARM64_VFSUB4_S
            return true
        }
        OP_SUB_FLOAT64X2 => {
            v.op = OP_ARM64_VFSUB2_D
            return true
        }
        OP_SUB_INT16X8 => {
            v.op = OP_ARM64_VSUB8_H
            return true
        }
        OP_SUB_INT32X4 => {
            v.op = OP_ARM64_VSUB4_S
            return true
        }
        OP_SUB_INT64X2 => {
            v.op = OP_ARM64_VSUB2_D
            return true
        }
        OP_SUB_INT8X16 => {
            v.op = OP_ARM64_VSUB16_B
            return true
        }
        OP_SUB_PTR => {
            v.op = OP_ARM64_SUB
            return true
        }
        OP_SUB_SATURATED_INT16X8 => {
            v.op = OP_ARM64_VSQSUB8_H
            return true
        }
        OP_SUB_SATURATED_INT32X4 => {
            v.op = OP_ARM64_VSQSUB4_S
            return true
        }
        OP_SUB_SATURATED_INT64X2 => {
            v.op = OP_ARM64_VSQSUB2_D
            return true
        }
        OP_SUB_SATURATED_INT8X16 => {
            v.op = OP_ARM64_VSQSUB16_B
            return true
        }
        OP_SUB_SATURATED_UINT16X8 => {
            v.op = OP_ARM64_VUQSUB8_H
            return true
        }
        OP_SUB_SATURATED_UINT32X4 => {
            v.op = OP_ARM64_VUQSUB4_S
            return true
        }
        OP_SUB_SATURATED_UINT64X2 => {
            v.op = OP_ARM64_VUQSUB2_D
            return true
        }
        OP_SUB_SATURATED_UINT8X16 => {
            v.op = OP_ARM64_VUQSUB16_B
            return true
        }
        OP_SUB_UINT16X8 => {
            v.op = OP_ARM64_VSUB8_H
            return true
        }
        OP_SUB_UINT32X4 => {
            v.op = OP_ARM64_VSUB4_S
            return true
        }
        OP_SUB_UINT64X2 => {
            v.op = OP_ARM64_VSUB2_D
            return true
        }
        OP_SUB_UINT8X16 => {
            v.op = OP_ARM64_VSUB16_B
            return true
        }
        OP_TAIL_CALL => {
            v.op = OP_ARM64_CAL_LTAIL
            return true
        }
        OP_TAIL_CALL_INTER => {
            v.op = OP_ARM64_CAL_LTAILINTER
            return true
        }
        OP_TRUNC => {
            v.op = OP_ARM64_FRINTZD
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
        OP_TRUNC_FLOAT32X4 => {
            v.op = OP_ARM64_VFRINTZ4_S
            return true
        }
        OP_TRUNC_FLOAT64X2 => {
            v.op = OP_ARM64_VFRINTZ2_D
            return true
        }
        OP_TRUNC_TO_INT16_INT32X4 => {
            v.op = OP_ARM64_VXTN4_S
            return true
        }
        OP_TRUNC_TO_INT32_INT64X2 => {
            v.op = OP_ARM64_VXTN2_D
            return true
        }
        OP_TRUNC_TO_INT8_INT16X8 => {
            v.op = OP_ARM64_VXTN8_H
            return true
        }
        OP_TRUNC_TO_UINT16_UINT32X4 => {
            v.op = OP_ARM64_VXTN4_S
            return true
        }
        OP_TRUNC_TO_UINT32_UINT64X2 => {
            v.op = OP_ARM64_VXTN2_D
            return true
        }
        OP_TRUNC_TO_UINT8_UINT16X8 => {
            v.op = OP_ARM64_VXTN8_H
            return true
        }
        OP_WB => {
            v.op = OP_ARM64_LOWERED_WB
            return true
        }
        OP_XOR16 => {
            v.op = OP_ARM64_XOR
            return true
        }
        OP_XOR32 => {
            v.op = OP_ARM64_XOR
            return true
        }
        OP_XOR64 => {
            v.op = OP_ARM64_XOR
            return true
        }
        OP_XOR8 => {
            v.op = OP_ARM64_XOR
            return true
        }
        OP_XOR_INT16X8 => {
            v.op = OP_ARM64_VEOR16_B
            return true
        }
        OP_XOR_INT32X4 => {
            v.op = OP_ARM64_VEOR16_B
            return true
        }
        OP_XOR_INT64X2 => {
            v.op = OP_ARM64_VEOR16_B
            return true
        }
        OP_XOR_INT8X16 => {
            v.op = OP_ARM64_VEOR16_B
            return true
        }
        OP_XOR_UINT16X8 => {
            v.op = OP_ARM64_VEOR16_B
            return true
        }
        OP_XOR_UINT32X4 => {
            v.op = OP_ARM64_VEOR16_B
            return true
        }
        OP_XOR_UINT64X2 => {
            v.op = OP_ARM64_VEOR16_B
            return true
        }
        OP_XOR_UINT8X16 => {
            v.op = OP_ARM64_VEOR16_B
            return true
        }
        OP_ZERO => {
            return rewrite_value_arm64_op_zero(v)
        }
        OP_ZERO_EXT16TO32 => {
            v.op = OP_ARM64_MOVH_UREG
            return true
        }
        OP_ZERO_EXT16TO64 => {
            v.op = OP_ARM64_MOVH_UREG
            return true
        }
        OP_ZERO_EXT32TO64 => {
            v.op = OP_ARM64_MOVW_UREG
            return true
        }
        OP_ZERO_EXT8TO16 => {
            v.op = OP_ARM64_MOVB_UREG
            return true
        }
        OP_ZERO_EXT8TO32 => {
            v.op = OP_ARM64_MOVB_UREG
            return true
        }
        OP_ZERO_EXT8TO64 => {
            v.op = OP_ARM64_MOVB_UREG
            return true
        }
        OP_ZERO_SIMD => {
            return rewrite_value_arm64_op_zero_simd(v)
        }
        OPBIT_SELECT_INT8X16 => {
            v.op = OP_ARM64_VBIF16_B
            return true
        }
        OPBIT_SELECT_NOT_INT8X16 => {
            v.op = OP_ARM64_VBIT16_B
            return true
        }
        OPBROADCAST1_TO16_INT8X16 => {
            return rewrite_value_arm64_opbroadcast1_to16_int8x16(v)
        }
        OPBROADCAST1_TO16_UINT8X16 => {
            return rewrite_value_arm64_opbroadcast1_to16_uint8x16(v)
        }
        OPBROADCAST1_TO2_FLOAT64X2 => {
            return rewrite_value_arm64_opbroadcast1_to2_float64x2(v)
        }
        OPBROADCAST1_TO2_INT64X2 => {
            return rewrite_value_arm64_opbroadcast1_to2_int64x2(v)
        }
        OPBROADCAST1_TO2_UINT64X2 => {
            return rewrite_value_arm64_opbroadcast1_to2_uint64x2(v)
        }
        OPBROADCAST1_TO4_FLOAT32X4 => {
            return rewrite_value_arm64_opbroadcast1_to4_float32x4(v)
        }
        OPBROADCAST1_TO4_INT32X4 => {
            return rewrite_value_arm64_opbroadcast1_to4_int32x4(v)
        }
        OPBROADCAST1_TO4_UINT32X4 => {
            return rewrite_value_arm64_opbroadcast1_to4_uint32x4(v)
        }
        OPBROADCAST1_TO8_INT16X8 => {
            return rewrite_value_arm64_opbroadcast1_to8_int16x8(v)
        }
        OPBROADCAST1_TO8_UINT16X8 => {
            return rewrite_value_arm64_opbroadcast1_to8_uint16x8(v)
        }
        OPCARRYLESS_MULTIPLY_WIDEN_LO_UINT64X2 => {
            v.op = OP_ARM64_VPMULL2_D
            return true
        }
        OPREDUCE_MAX_FLOAT32X4 => {
            v.op = OP_ARM64_VFMAXV4_S
            return true
        }
        OPREDUCE_MAX_INT16X8 => {
            v.op = OP_ARM64_VSMAXV8_H
            return true
        }
        OPREDUCE_MAX_INT32X4 => {
            v.op = OP_ARM64_VSMAXV4_S
            return true
        }
        OPREDUCE_MAX_INT8X16 => {
            v.op = OP_ARM64_VSMAXV16_B
            return true
        }
        OPREDUCE_MAX_UINT16X8 => {
            v.op = OP_ARM64_VUMAXV8_H
            return true
        }
        OPREDUCE_MAX_UINT32X4 => {
            v.op = OP_ARM64_VUMAXV4_S
            return true
        }
        OPREDUCE_MAX_UINT8X16 => {
            v.op = OP_ARM64_VUMAXV16_B
            return true
        }
        OPREDUCE_MIN_FLOAT32X4 => {
            v.op = OP_ARM64_VFMINV4_S
            return true
        }
        OPREDUCE_MIN_INT16X8 => {
            v.op = OP_ARM64_VSMINV8_H
            return true
        }
        OPREDUCE_MIN_INT32X4 => {
            v.op = OP_ARM64_VSMINV4_S
            return true
        }
        OPREDUCE_MIN_INT8X16 => {
            v.op = OP_ARM64_VSMINV16_B
            return true
        }
        OPREDUCE_MIN_UINT16X8 => {
            v.op = OP_ARM64_VUMINV8_H
            return true
        }
        OPREDUCE_MIN_UINT32X4 => {
            v.op = OP_ARM64_VUMINV4_S
            return true
        }
        OPREDUCE_MIN_UINT8X16 => {
            v.op = OP_ARM64_VUMINV16_B
            return true
        }
        OPREDUCE_SUM_INT16X8 => {
            v.op = OP_ARM64_VADDV8_H
            return true
        }
        OPREDUCE_SUM_INT32X4 => {
            v.op = OP_ARM64_VADDV4_S
            return true
        }
        OPREDUCE_SUM_INT8X16 => {
            v.op = OP_ARM64_VADDV16_B
            return true
        }
        OPREDUCE_SUM_UINT16X8 => {
            v.op = OP_ARM64_VADDV8_H
            return true
        }
        OPREDUCE_SUM_UINT32X4 => {
            v.op = OP_ARM64_VADDV4_S
            return true
        }
        OPREDUCE_SUM_UINT8X16 => {
            v.op = OP_ARM64_VADDV16_B
            return true
        }
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_adc_sflags cmd/compile/internal/ssa.rewriteValueARM64_OpARM64ADCSflags
function rewrite_value_arm64_op_arm64_adc_sflags(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        if v_2.op != OP_SELECT1 or v_2.type != types::type_flags {
            break
        }
        let v_2_0 = v_2.args[0]
        if v_2_0.op != OP_ARM64_ADD_SCONSTFLAGS or aux_int_to_int64(v_2_0.aux_int) != -1 {
            break
        }
        let v_2_0_0 = v_2_0.args[0]
        if v_2_0_0.op != OP_ARM64_AD_CZEROCARRY or v_2_0_0.type != typ.u_int64 {
            break
        }
        let c = v_2_0_0.args[0]
        v.reset(OP_ARM64_ADC_SFLAGS)
        v.add_arg3(x, y, c)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if v_2.op != OP_SELECT1 or v_2.type != types::type_flags {
            break
        }
        let v_2_0 = v_2.args[0]
        if v_2_0.op != OP_ARM64_ADD_SCONSTFLAGS or aux_int_to_int64(v_2_0.aux_int) != -1 {
            break
        }
        let v_2_0_0 = v_2_0.args[0]
        if v_2_0_0.op != OP_ARM64_MOV_DCONST or aux_int_to_int64(v_2_0_0.aux_int) != 0 {
            break
        }
        v.reset(OP_ARM64_ADD_SFLAGS)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_add cmd/compile/internal/ssa.rewriteValueARM64_OpARM64ADD
function rewrite_value_arm64_op_arm64_add(mutable v: &Value) -> boolean {
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    let mutable b = v.block
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                if v_1.op != OP_ARM64_MOV_DCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let mutable t = v_1.type
                let c = aux_int_to_int64(v_1.aux_int)
                if not (not t.is_ptr()) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_ARM64_AD_DCONST)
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
                let a = v_0
                let l = v_1
                if l.op != OP_ARM64_MUL {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let y = l.args[1]
                let x = l.args[0]
                if not (l.uses == 1 and clobber(l)) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_ARM64_MADD)
                v.add_arg3(a, x, y)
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
                let a = v_0
                let l = v_1
                if l.op != OP_ARM64_MNEG {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let y = l.args[1]
                let x = l.args[0]
                if not (l.uses == 1 and clobber(l)) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_ARM64_MSUB)
                v.add_arg3(a, x, y)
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
                let a = v_0
                let l = v_1
                if l.op != OP_ARM64_MULW {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let y = l.args[1]
                let x = l.args[0]
                if not (v.type.size() <= 4 and l.uses == 1 and clobber(l)) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_ARM64_MADDW)
                v.add_arg3(a, x, y)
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
                let a = v_0
                let l = v_1
                if l.op != OP_ARM64_MNEGW {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let y = l.args[1]
                let x = l.args[0]
                if not (v.type.size() <= 4 and l.uses == 1 and clobber(l)) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_ARM64_MSUBW)
                v.add_arg3(a, x, y)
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
                let a = v_0
                let p = v_1
                if p.op != OP_ARM64_AD_DCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int64(p.aux_int)
                let m = p.args[0]
                if m.op != OP_ARM64_MUL or not (p.uses == 1 and m.uses == 1 and not t.is_ptr_shaped()) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_ARM64_AD_DCONST)
                v.aux_int = int64_to_aux_int(c)
                let mutable v0 = b.new_value0(v.pos, OP_ARM64_ADD, v.type)
                v0.add_arg2(a, m)
                v.add_arg(v0)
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
                let a = v_0
                let p = v_1
                if p.op != OP_ARM64_AD_DCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int64(p.aux_int)
                let m = p.args[0]
                if m.op != OP_ARM64_MULW or not (p.uses == 1 and m.uses == 1 and not t.is_ptr_shaped()) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_ARM64_AD_DCONST)
                v.aux_int = int64_to_aux_int(c)
                let mutable v0 = b.new_value0(v.pos, OP_ARM64_ADD, v.type)
                v0.add_arg2(a, m)
                v.add_arg(v0)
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
                let a = v_0
                let p = v_1
                if p.op != OP_ARM64_AD_DCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int64(p.aux_int)
                let m = p.args[0]
                if m.op != OP_ARM64_MNEG or not (p.uses == 1 and m.uses == 1 and not t.is_ptr_shaped()) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_ARM64_AD_DCONST)
                v.aux_int = int64_to_aux_int(c)
                let mutable v0 = b.new_value0(v.pos, OP_ARM64_ADD, v.type)
                v0.add_arg2(a, m)
                v.add_arg(v0)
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
                let a = v_0
                let p = v_1
                if p.op != OP_ARM64_AD_DCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int64(p.aux_int)
                let m = p.args[0]
                if m.op != OP_ARM64_MNEGW or not (p.uses == 1 and m.uses == 1 and not t.is_ptr_shaped()) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_ARM64_AD_DCONST)
                v.aux_int = int64_to_aux_int(c)
                let mutable v0 = b.new_value0(v.pos, OP_ARM64_ADD, v.type)
                v0.add_arg2(a, m)
                v.add_arg(v0)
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
                let a = v_0
                let p = v_1
                if p.op != OP_ARM64_SU_BCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int64(p.aux_int)
                let m = p.args[0]
                if m.op != OP_ARM64_MUL or not (p.uses == 1 and m.uses == 1 and not t.is_ptr_shaped()) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_ARM64_SU_BCONST)
                v.aux_int = int64_to_aux_int(c)
                let mutable v0 = b.new_value0(v.pos, OP_ARM64_ADD, v.type)
                v0.add_arg2(a, m)
                v.add_arg(v0)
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
                let a = v_0
                let p = v_1
                if p.op != OP_ARM64_SU_BCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int64(p.aux_int)
                let m = p.args[0]
                if m.op != OP_ARM64_MULW or not (p.uses == 1 and m.uses == 1 and not t.is_ptr_shaped()) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_ARM64_SU_BCONST)
                v.aux_int = int64_to_aux_int(c)
                let mutable v0 = b.new_value0(v.pos, OP_ARM64_ADD, v.type)
                v0.add_arg2(a, m)
                v.add_arg(v0)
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
                let a = v_0
                let p = v_1
                if p.op != OP_ARM64_SU_BCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int64(p.aux_int)
                let m = p.args[0]
                if m.op != OP_ARM64_MNEG or not (p.uses == 1 and m.uses == 1 and not t.is_ptr_shaped()) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_ARM64_SU_BCONST)
                v.aux_int = int64_to_aux_int(c)
                let mutable v0 = b.new_value0(v.pos, OP_ARM64_ADD, v.type)
                v0.add_arg2(a, m)
                v.add_arg(v0)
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
                let a = v_0
                let p = v_1
                if p.op != OP_ARM64_SU_BCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int64(p.aux_int)
                let m = p.args[0]
                if m.op != OP_ARM64_MNEGW or not (p.uses == 1 and m.uses == 1 and not t.is_ptr_shaped()) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_ARM64_SU_BCONST)
                v.aux_int = int64_to_aux_int(c)
                let mutable v0 = b.new_value0(v.pos, OP_ARM64_ADD, v.type)
                v0.add_arg2(a, m)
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
                if v_1.op != OP_ARM64_NEG {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let y = v_1.args[0]
                v.reset(OP_ARM64_SUB)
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
                let x0 = v_0
                let x1 = v_1
                if x1.op != OP_ARM64_SL_LCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int64(x1.aux_int)
                let y = x1.args[0]
                if not clobber_if_dead(x1) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_ARM64_AD_DSHIFT_LL)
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
                let x0 = v_0
                let x1 = v_1
                if x1.op != OP_ARM64_SR_LCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int64(x1.aux_int)
                let y = x1.args[0]
                if not clobber_if_dead(x1) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_ARM64_AD_DSHIFT_RL)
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
                let x0 = v_0
                let x1 = v_1
                if x1.op != OP_ARM64_SR_ACONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int64(x1.aux_int)
                let y = x1.args[0]
                if not clobber_if_dead(x1) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_ARM64_AD_DSHIFT_RA)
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
                let x0 = v_0
                let x1 = v_1
                if x1.op != OP_ARM64_AN_DSHIFT_RA or aux_int_to_int64(x1.aux_int) != 63 {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let z = x1.args[1]
                let x2 = x1.args[0]
                if x2.op != OP_ARM64_SL_LCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let sl = aux_int_to_int64(x2.aux_int)
                let y = x2.args[0]
                if not (x1.uses == 1 and x2.uses == 1) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_ARM64_AD_DSHIFT_LL)
                v.aux_int = int64_to_aux_int(sl)
                let mutable v0 = b.new_value0(v.pos, OP_ARM64_AN_DSHIFT_RA, y.type)
                v0.aux_int = int64_to_aux_int(63)
                v0.add_arg2(y, z)
                v.add_arg2(x0, v0)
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
                if x1.op != OP_ARM64_AN_DSHIFT_LL {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let sl = aux_int_to_int64(x1.aux_int)
                let y = x1.args[1]
                let x2 = x1.args[0]
                if x2.op != OP_ARM64_SR_ACONST or aux_int_to_int64(x2.aux_int) != 63 {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let z = x2.args[0]
                if not (x1.uses == 1 and x2.uses == 1) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_ARM64_AD_DSHIFT_LL)
                v.aux_int = int64_to_aux_int(sl)
                let mutable v0 = b.new_value0(v.pos, OP_ARM64_AN_DSHIFT_RA, y.type)
                v0.aux_int = int64_to_aux_int(63)
                v0.add_arg2(y, z)
                v.add_arg2(x0, v0)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_add_sflags cmd/compile/internal/ssa.rewriteValueARM64_OpARM64ADDSflags
function rewrite_value_arm64_op_arm64_add_sflags(mutable v: &Value) -> boolean {
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                if v_1.op != OP_ARM64_MOV_DCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int64(v_1.aux_int)
                v.reset(OP_ARM64_ADD_SCONSTFLAGS)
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

//go:linkname rewrite_value_arm64_op_arm64_ad_dconst cmd/compile/internal/ssa.rewriteValueARM64_OpARM64ADDconst
function rewrite_value_arm64_op_arm64_ad_dconst(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let off1 = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_MOV_DADDR {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym = aux_to_sym(v_0.aux)
        let ptr = v_0.args[0]
        if not is32_bit(off1 + (off2 as int64)) {
            break
        }
        v.reset(OP_ARM64_MOV_DADDR)
        v.aux_int = int32_to_aux_int((off1 as int32) + off2)
        v.aux = sym_to_aux(sym)
        v.add_arg(ptr)
        return true
    }
    loop {
        let c = aux_int_to_int64(v.aux_int)
        let y = v_0
        if not (c < 0) {
            break
        }
        v.reset(OP_ARM64_SU_BCONST)
        v.aux_int = int64_to_aux_int(-c)
        v.add_arg(y)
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
        if v_0.op != OP_ARM64_MOV_DCONST {
            break
        }
        let d = aux_int_to_int64(v_0.aux_int)
        v.reset(OP_ARM64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(c + d)
        return true
    }
    loop {
        let c = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_AD_DCONST {
            break
        }
        let d = aux_int_to_int64(v_0.aux_int)
        let x = v_0.args[0]
        v.reset(OP_ARM64_AD_DCONST)
        v.aux_int = int64_to_aux_int(c + d)
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_SU_BCONST {
            break
        }
        let d = aux_int_to_int64(v_0.aux_int)
        let x = v_0.args[0]
        v.reset(OP_ARM64_AD_DCONST)
        v.aux_int = int64_to_aux_int(c - d)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_ad_dshift_ll cmd/compile/internal/ssa.rewriteValueARM64_OpARM64ADDshiftLL
function rewrite_value_arm64_op_arm64_ad_dshift_ll(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let d = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let x = v_1
        v.reset(OP_ARM64_AD_DCONST)
        v.aux_int = int64_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_SL_LCONST, x.type)
        v0.aux_int = int64_to_aux_int(d)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    loop {
        let d = aux_int_to_int64(v.aux_int)
        let x = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        v.reset(OP_ARM64_AD_DCONST)
        v.aux_int = int64_to_aux_int(((c as uint64) << (d as uint64)) as int64)
        v.add_arg(x)
        return true
    }
    loop {
        if v.type != typ.u_int16 or aux_int_to_int64(v.aux_int) != 8 or v_0.op != OP_ARM64_UBFX or v_0.type != typ.u_int16 or aux_int_to_arm64_bit_field(v_0.aux_int) != arm_bf_aux_int(8, 8) {
            break
        }
        let x = v_0.args[0]
        if x != v_1 {
            break
        }
        v.reset(OP_ARM64_REV16_W)
        v.add_arg(x)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 8 or v_0.op != OP_ARM64_UBFX or aux_int_to_arm64_bit_field(v_0.aux_int) != arm_bf_aux_int(8, 24) {
            break
        }
        let v_0_0 = v_0.args[0]
        if v_0_0.op != OP_ARM64_AN_DCONST {
            break
        }
        let c1 = aux_int_to_int64(v_0_0.aux_int)
        let x = v_0_0.args[0]
        if v_1.op != OP_ARM64_AN_DCONST {
            break
        }
        let c2 = aux_int_to_int64(v_1.aux_int)
        if x != v_1.args[0] or not (c1 as uint32 == 0xff00ff00 and c2 as uint32 == 0x00ff00ff) {
            break
        }
        v.reset(OP_ARM64_REV16_W)
        v.add_arg(x)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 8 or v_0.op != OP_ARM64_SR_LCONST or aux_int_to_int64(v_0.aux_int) != 8 {
            break
        }
        let v_0_0 = v_0.args[0]
        if v_0_0.op != OP_ARM64_AN_DCONST {
            break
        }
        let c1 = aux_int_to_int64(v_0_0.aux_int)
        let x = v_0_0.args[0]
        if v_1.op != OP_ARM64_AN_DCONST {
            break
        }
        let c2 = aux_int_to_int64(v_1.aux_int)
        if x != v_1.args[0] or not (c1 as uint64 == 0xff00ff00ff00ff00 and c2 as uint64 == 0x00ff00ff00ff00ff) {
            break
        }
        v.reset(OP_ARM64_REV16)
        v.add_arg(x)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 8 or v_0.op != OP_ARM64_SR_LCONST or aux_int_to_int64(v_0.aux_int) != 8 {
            break
        }
        let v_0_0 = v_0.args[0]
        if v_0_0.op != OP_ARM64_AN_DCONST {
            break
        }
        let c1 = aux_int_to_int64(v_0_0.aux_int)
        let x = v_0_0.args[0]
        if v_1.op != OP_ARM64_AN_DCONST {
            break
        }
        let c2 = aux_int_to_int64(v_1.aux_int)
        if x != v_1.args[0] or not (c1 as uint64 == 0xff00ff00 and c2 as uint64 == 0x00ff00ff) {
            break
        }
        v.reset(OP_ARM64_REV16)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_AN_DCONST, x.type)
        v0.aux_int = int64_to_aux_int(0xffffffff)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    loop {
        let c = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_SR_LCONST or aux_int_to_int64(v_0.aux_int) != 64 - c {
            break
        }
        let x = v_0.args[0]
        let x2 = v_1
        v.reset(OP_ARM64_EXT_RCONST)
        v.aux_int = int64_to_aux_int(64 - c)
        v.add_arg2(x2, x)
        return true
    }
    loop {
        let mutable t = v.type
        let c = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_UBFX {
            break
        }
        let bfc = aux_int_to_arm64_bit_field(v_0.aux_int)
        let x = v_0.args[0]
        let x2 = v_1
        if not (c < 32 and t.size() == 4 and bfc == arm_bf_aux_int(32 - c, c)) {
            break
        }
        v.reset(OP_ARM64_EXTR_WCONST)
        v.aux_int = int64_to_aux_int(32 - c)
        v.add_arg2(x2, x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_ad_dshift_ra cmd/compile/internal/ssa.rewriteValueARM64_OpARM64ADDshiftRA
function rewrite_value_arm64_op_arm64_ad_dshift_ra(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let d = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let x = v_1
        v.reset(OP_ARM64_AD_DCONST)
        v.aux_int = int64_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_SR_ACONST, x.type)
        v0.aux_int = int64_to_aux_int(d)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    loop {
        let d = aux_int_to_int64(v.aux_int)
        let x = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        v.reset(OP_ARM64_AD_DCONST)
        v.aux_int = int64_to_aux_int(c >> (d as uint64))
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_ad_dshift_rl cmd/compile/internal/ssa.rewriteValueARM64_OpARM64ADDshiftRL
function rewrite_value_arm64_op_arm64_ad_dshift_rl(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let d = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let x = v_1
        v.reset(OP_ARM64_AD_DCONST)
        v.aux_int = int64_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_SR_LCONST, x.type)
        v0.aux_int = int64_to_aux_int(d)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    loop {
        let d = aux_int_to_int64(v.aux_int)
        let x = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        v.reset(OP_ARM64_AD_DCONST)
        v.aux_int = int64_to_aux_int(((c as uint64) >> (d as uint64)) as int64)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_and cmd/compile/internal/ssa.rewriteValueARM64_OpARM64AND
function rewrite_value_arm64_op_arm64_and(mutable v: &Value) -> boolean {
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                if v_1.op != OP_ARM64_MOV_DCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int64(v_1.aux_int)
                v.reset(OP_ARM64_AN_DCONST)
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
                if v_1.op != OP_ARM64_MVN {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let y = v_1.args[0]
                v.reset(OP_ARM64_BIC)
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
                let x0 = v_0
                let x1 = v_1
                if x1.op != OP_ARM64_SL_LCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int64(x1.aux_int)
                let y = x1.args[0]
                if not clobber_if_dead(x1) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_ARM64_AN_DSHIFT_LL)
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
                let x0 = v_0
                let x1 = v_1
                if x1.op != OP_ARM64_SR_LCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int64(x1.aux_int)
                let y = x1.args[0]
                if not clobber_if_dead(x1) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_ARM64_AN_DSHIFT_RL)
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
                let x0 = v_0
                let x1 = v_1
                if x1.op != OP_ARM64_SR_ACONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int64(x1.aux_int)
                let y = x1.args[0]
                if not clobber_if_dead(x1) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_ARM64_AN_DSHIFT_RA)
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
                let x0 = v_0
                let x1 = v_1
                if x1.op != OP_ARM64_RO_RCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int64(x1.aux_int)
                let y = x1.args[0]
                if not clobber_if_dead(x1) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_ARM64_AN_DSHIFT_RO)
                v.aux_int = int64_to_aux_int(c)
                v.add_arg2(x0, y)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_an_dconst cmd/compile/internal/ssa.rewriteValueARM64_OpARM64ANDconst
function rewrite_value_arm64_op_arm64_an_dconst(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if aux_int_to_int64(v.aux_int) != 0 {
            break
        }
        v.reset(OP_ARM64_MOV_DCONST)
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
        if v_0.op != OP_ARM64_MOV_DCONST {
            break
        }
        let d = aux_int_to_int64(v_0.aux_int)
        v.reset(OP_ARM64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(c & d)
        return true
    }
    loop {
        let c = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_AN_DCONST {
            break
        }
        let d = aux_int_to_int64(v_0.aux_int)
        let x = v_0.args[0]
        v.reset(OP_ARM64_AN_DCONST)
        v.aux_int = int64_to_aux_int(c & d)
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_MOVW_UREG {
            break
        }
        let x = v_0.args[0]
        v.reset(OP_ARM64_AN_DCONST)
        v.aux_int = int64_to_aux_int(c & ((1 << 32) - 1))
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_MOVH_UREG {
            break
        }
        let x = v_0.args[0]
        v.reset(OP_ARM64_AN_DCONST)
        v.aux_int = int64_to_aux_int(c & ((1 << 16) - 1))
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_MOVB_UREG {
            break
        }
        let x = v_0.args[0]
        v.reset(OP_ARM64_AN_DCONST)
        v.aux_int = int64_to_aux_int(c & ((1 << 8) - 1))
        v.add_arg(x)
        return true
    }
    loop {
        let ac = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_SL_LCONST {
            break
        }
        let sc = aux_int_to_int64(v_0.aux_int)
        let x = v_0.args[0]
        if not is_arm64_bf_mask(sc, ac, sc) {
            break
        }
        v.reset(OP_ARM64_UBFIZ)
        v.aux_int = arm64_bit_field_to_aux_int(arm_bf_aux_int(sc, arm64_bf_width(ac, sc)))
        v.add_arg(x)
        return true
    }
    loop {
        let ac = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_SR_LCONST {
            break
        }
        let sc = aux_int_to_int64(v_0.aux_int)
        let x = v_0.args[0]
        if not is_arm64_bf_mask(sc, ac, 0) {
            break
        }
        v.reset(OP_ARM64_UBFX)
        v.aux_int = arm64_bit_field_to_aux_int(arm_bf_aux_int(sc, arm64_bf_width(ac, 0)))
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_UBFX {
            break
        }
        let bfc = aux_int_to_arm64_bit_field(v_0.aux_int)
        let x = v_0.args[0]
        if not is_arm64_bf_mask(0, c, 0) {
            break
        }
        v.reset(OP_ARM64_UBFX)
        v.aux_int = arm64_bit_field_to_aux_int(arm_bf_aux_int(bfc.lsb(), min(bfc.width(), arm64_bf_width(c, 0))))
        v.add_arg(x)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 0xffffffff {
            break
        }
        let x = v_0
        v.reset(OP_ARM64_MOVW_UREG)
        v.add_arg(x)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 0xffff {
            break
        }
        let x = v_0
        v.reset(OP_ARM64_MOVH_UREG)
        v.add_arg(x)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 0xff {
            break
        }
        let x = v_0
        v.reset(OP_ARM64_MOVB_UREG)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_an_dshift_ll cmd/compile/internal/ssa.rewriteValueARM64_OpARM64ANDshiftLL
function rewrite_value_arm64_op_arm64_an_dshift_ll(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let d = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let x = v_1
        v.reset(OP_ARM64_AN_DCONST)
        v.aux_int = int64_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_SL_LCONST, x.type)
        v0.aux_int = int64_to_aux_int(d)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    loop {
        let d = aux_int_to_int64(v.aux_int)
        let x = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        v.reset(OP_ARM64_AN_DCONST)
        v.aux_int = int64_to_aux_int(((c as uint64) << (d as uint64)) as int64)
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_int64(v.aux_int)
        let y = v_0
        if y.op != OP_ARM64_SL_LCONST or aux_int_to_int64(y.aux_int) != c {
            break
        }
        let x = y.args[0]
        if x != v_1 {
            break
        }
        v.copy_of(y)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_an_dshift_ra cmd/compile/internal/ssa.rewriteValueARM64_OpARM64ANDshiftRA
function rewrite_value_arm64_op_arm64_an_dshift_ra(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let d = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let x = v_1
        v.reset(OP_ARM64_AN_DCONST)
        v.aux_int = int64_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_SR_ACONST, x.type)
        v0.aux_int = int64_to_aux_int(d)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    loop {
        let d = aux_int_to_int64(v.aux_int)
        let x = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        v.reset(OP_ARM64_AN_DCONST)
        v.aux_int = int64_to_aux_int(c >> (d as uint64))
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_int64(v.aux_int)
        let y = v_0
        if y.op != OP_ARM64_SR_ACONST or aux_int_to_int64(y.aux_int) != c {
            break
        }
        let x = y.args[0]
        if x != v_1 {
            break
        }
        v.copy_of(y)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_an_dshift_rl cmd/compile/internal/ssa.rewriteValueARM64_OpARM64ANDshiftRL
function rewrite_value_arm64_op_arm64_an_dshift_rl(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let d = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let x = v_1
        v.reset(OP_ARM64_AN_DCONST)
        v.aux_int = int64_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_SR_LCONST, x.type)
        v0.aux_int = int64_to_aux_int(d)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    loop {
        let d = aux_int_to_int64(v.aux_int)
        let x = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        v.reset(OP_ARM64_AN_DCONST)
        v.aux_int = int64_to_aux_int(((c as uint64) >> (d as uint64)) as int64)
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_int64(v.aux_int)
        let y = v_0
        if y.op != OP_ARM64_SR_LCONST or aux_int_to_int64(y.aux_int) != c {
            break
        }
        let x = y.args[0]
        if x != v_1 {
            break
        }
        v.copy_of(y)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_an_dshift_ro cmd/compile/internal/ssa.rewriteValueARM64_OpARM64ANDshiftRO
function rewrite_value_arm64_op_arm64_an_dshift_ro(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let d = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let x = v_1
        v.reset(OP_ARM64_AN_DCONST)
        v.aux_int = int64_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_RO_RCONST, x.type)
        v0.aux_int = int64_to_aux_int(d)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    loop {
        let d = aux_int_to_int64(v.aux_int)
        let x = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        v.reset(OP_ARM64_AN_DCONST)
        v.aux_int = int64_to_aux_int(rotate_right64(c, d))
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_int64(v.aux_int)
        let y = v_0
        if y.op != OP_ARM64_RO_RCONST or aux_int_to_int64(y.aux_int) != c {
            break
        }
        let x = y.args[0]
        if x != v_1 {
            break
        }
        v.copy_of(y)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_bic cmd/compile/internal/ssa.rewriteValueARM64_OpARM64BIC
function rewrite_value_arm64_op_arm64_bic(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        v.reset(OP_ARM64_AN_DCONST)
        v.aux_int = int64_to_aux_int(~c)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x != v_1 {
            break
        }
        v.reset(OP_ARM64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(0)
        return true
    }
    loop {
        let x0 = v_0
        let x1 = v_1
        if x1.op != OP_ARM64_SL_LCONST {
            break
        }
        let c = aux_int_to_int64(x1.aux_int)
        let y = x1.args[0]
        if not clobber_if_dead(x1) {
            break
        }
        v.reset(OP_ARM64_BI_CSHIFT_LL)
        v.aux_int = int64_to_aux_int(c)
        v.add_arg2(x0, y)
        return true
    }
    loop {
        let x0 = v_0
        let x1 = v_1
        if x1.op != OP_ARM64_SR_LCONST {
            break
        }
        let c = aux_int_to_int64(x1.aux_int)
        let y = x1.args[0]
        if not clobber_if_dead(x1) {
            break
        }
        v.reset(OP_ARM64_BI_CSHIFT_RL)
        v.aux_int = int64_to_aux_int(c)
        v.add_arg2(x0, y)
        return true
    }
    loop {
        let x0 = v_0
        let x1 = v_1
        if x1.op != OP_ARM64_SR_ACONST {
            break
        }
        let c = aux_int_to_int64(x1.aux_int)
        let y = x1.args[0]
        if not clobber_if_dead(x1) {
            break
        }
        v.reset(OP_ARM64_BI_CSHIFT_RA)
        v.aux_int = int64_to_aux_int(c)
        v.add_arg2(x0, y)
        return true
    }
    loop {
        let x0 = v_0
        let x1 = v_1
        if x1.op != OP_ARM64_RO_RCONST {
            break
        }
        let c = aux_int_to_int64(x1.aux_int)
        let y = x1.args[0]
        if not clobber_if_dead(x1) {
            break
        }
        v.reset(OP_ARM64_BI_CSHIFT_RO)
        v.aux_int = int64_to_aux_int(c)
        v.add_arg2(x0, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_bi_cshift_ll cmd/compile/internal/ssa.rewriteValueARM64_OpARM64BICshiftLL
function rewrite_value_arm64_op_arm64_bi_cshift_ll(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let d = aux_int_to_int64(v.aux_int)
        let x = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        v.reset(OP_ARM64_AN_DCONST)
        v.aux_int = int64_to_aux_int(~(((c as uint64) << (d as uint64)) as int64))
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_SL_LCONST or aux_int_to_int64(v_0.aux_int) != c {
            break
        }
        let x = v_0.args[0]
        if x != v_1 {
            break
        }
        v.reset(OP_ARM64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(0)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_bi_cshift_ra cmd/compile/internal/ssa.rewriteValueARM64_OpARM64BICshiftRA
function rewrite_value_arm64_op_arm64_bi_cshift_ra(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let d = aux_int_to_int64(v.aux_int)
        let x = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        v.reset(OP_ARM64_AN_DCONST)
        v.aux_int = int64_to_aux_int(~(c >> (d as uint64)))
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_SR_ACONST or aux_int_to_int64(v_0.aux_int) != c {
            break
        }
        let x = v_0.args[0]
        if x != v_1 {
            break
        }
        v.reset(OP_ARM64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(0)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_bi_cshift_rl cmd/compile/internal/ssa.rewriteValueARM64_OpARM64BICshiftRL
function rewrite_value_arm64_op_arm64_bi_cshift_rl(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let d = aux_int_to_int64(v.aux_int)
        let x = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        v.reset(OP_ARM64_AN_DCONST)
        v.aux_int = int64_to_aux_int(~(((c as uint64) >> (d as uint64)) as int64))
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_SR_LCONST or aux_int_to_int64(v_0.aux_int) != c {
            break
        }
        let x = v_0.args[0]
        if x != v_1 {
            break
        }
        v.reset(OP_ARM64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(0)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_bi_cshift_ro cmd/compile/internal/ssa.rewriteValueARM64_OpARM64BICshiftRO
function rewrite_value_arm64_op_arm64_bi_cshift_ro(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let d = aux_int_to_int64(v.aux_int)
        let x = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        v.reset(OP_ARM64_AN_DCONST)
        v.aux_int = int64_to_aux_int(~rotate_right64(c, d))
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_RO_RCONST or aux_int_to_int64(v_0.aux_int) != c {
            break
        }
        let x = v_0.args[0]
        if x != v_1 {
            break
        }
        v.reset(OP_ARM64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(0)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_cmn cmd/compile/internal/ssa.rewriteValueARM64_OpARM64CMN
function rewrite_value_arm64_op_arm64_cmn(mutable v: &Value) -> boolean {
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                if v_1.op != OP_ARM64_MOV_DCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int64(v_1.aux_int)
                v.reset(OP_ARM64_CM_NCONST)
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
                if x1.op != OP_ARM64_SL_LCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int64(x1.aux_int)
                let y = x1.args[0]
                if not clobber_if_dead(x1) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_ARM64_CM_NSHIFT_LL)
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
                let x0 = v_0
                let x1 = v_1
                if x1.op != OP_ARM64_SR_LCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int64(x1.aux_int)
                let y = x1.args[0]
                if not clobber_if_dead(x1) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_ARM64_CM_NSHIFT_RL)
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
                let x0 = v_0
                let x1 = v_1
                if x1.op != OP_ARM64_SR_ACONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int64(x1.aux_int)
                let y = x1.args[0]
                if not clobber_if_dead(x1) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_ARM64_CM_NSHIFT_RA)
                v.aux_int = int64_to_aux_int(c)
                v.add_arg2(x0, y)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_cmnw cmd/compile/internal/ssa.rewriteValueARM64_OpARM64CMNW
function rewrite_value_arm64_op_arm64_cmnw(mutable v: &Value) -> boolean {
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                if v_1.op != OP_ARM64_MOV_DCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int64(v_1.aux_int)
                v.reset(OP_ARM64_CMN_WCONST)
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

//go:linkname rewrite_value_arm64_op_arm64_cmn_wconst cmd/compile/internal/ssa.rewriteValueARM64_OpARM64CMNWconst
function rewrite_value_arm64_op_arm64_cmn_wconst(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let c = aux_int_to_int32(v.aux_int)
        let y = v_0
        if not (c < 0 and c != -1 << 31) {
            break
        }
        v.reset(OP_ARM64_CMP_WCONST)
        v.aux_int = int32_to_aux_int(-c)
        v.add_arg(y)
        return true
    }
    loop {
        let y = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_ARM64_MOV_DCONST {
            break
        }
        let x = aux_int_to_int64(v_0.aux_int)
        v.reset(OP_ARM64_FLAG_CONSTANT)
        v.aux_int = flag_constant_to_aux_int(add_flags32(x as int32, y))
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_cm_nconst cmd/compile/internal/ssa.rewriteValueARM64_OpARM64CMNconst
function rewrite_value_arm64_op_arm64_cm_nconst(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let c = aux_int_to_int64(v.aux_int)
        let y = v_0
        if not (c < 0 and c != -1 << 63) {
            break
        }
        v.reset(OP_ARM64_CM_PCONST)
        v.aux_int = int64_to_aux_int(-c)
        v.add_arg(y)
        return true
    }
    loop {
        let y = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_MOV_DCONST {
            break
        }
        let x = aux_int_to_int64(v_0.aux_int)
        v.reset(OP_ARM64_FLAG_CONSTANT)
        v.aux_int = flag_constant_to_aux_int(add_flags64(x, y))
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_cm_nshift_ll cmd/compile/internal/ssa.rewriteValueARM64_OpARM64CMNshiftLL
function rewrite_value_arm64_op_arm64_cm_nshift_ll(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let d = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let x = v_1
        v.reset(OP_ARM64_CM_NCONST)
        v.aux_int = int64_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_SL_LCONST, x.type)
        v0.aux_int = int64_to_aux_int(d)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    loop {
        let d = aux_int_to_int64(v.aux_int)
        let x = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        v.reset(OP_ARM64_CM_NCONST)
        v.aux_int = int64_to_aux_int(((c as uint64) << (d as uint64)) as int64)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_cm_nshift_ra cmd/compile/internal/ssa.rewriteValueARM64_OpARM64CMNshiftRA
function rewrite_value_arm64_op_arm64_cm_nshift_ra(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let d = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let x = v_1
        v.reset(OP_ARM64_CM_NCONST)
        v.aux_int = int64_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_SR_ACONST, x.type)
        v0.aux_int = int64_to_aux_int(d)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    loop {
        let d = aux_int_to_int64(v.aux_int)
        let x = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        v.reset(OP_ARM64_CM_NCONST)
        v.aux_int = int64_to_aux_int(c >> (d as uint64))
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_cm_nshift_rl cmd/compile/internal/ssa.rewriteValueARM64_OpARM64CMNshiftRL
function rewrite_value_arm64_op_arm64_cm_nshift_rl(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let d = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let x = v_1
        v.reset(OP_ARM64_CM_NCONST)
        v.aux_int = int64_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_SR_LCONST, x.type)
        v0.aux_int = int64_to_aux_int(d)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    loop {
        let d = aux_int_to_int64(v.aux_int)
        let x = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        v.reset(OP_ARM64_CM_NCONST)
        v.aux_int = int64_to_aux_int(((c as uint64) >> (d as uint64)) as int64)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_cmp cmd/compile/internal/ssa.rewriteValueARM64_OpARM64CMP
function rewrite_value_arm64_op_arm64_cmp(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        v.reset(OP_ARM64_CM_PCONST)
        v.aux_int = int64_to_aux_int(c)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let x = v_1
        v.reset(OP_ARM64_INVERT_FLAGS)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_CM_PCONST, types::type_flags)
        v0.aux_int = int64_to_aux_int(c)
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
        v.reset(OP_ARM64_INVERT_FLAGS)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_CMP, types::type_flags)
        v0.add_arg2(y, x)
        v.add_arg(v0)
        return true
    }
    loop {
        let x0 = v_0
        let x1 = v_1
        if x1.op != OP_ARM64_SL_LCONST {
            break
        }
        let c = aux_int_to_int64(x1.aux_int)
        let y = x1.args[0]
        if not clobber_if_dead(x1) {
            break
        }
        v.reset(OP_ARM64_CM_PSHIFT_LL)
        v.aux_int = int64_to_aux_int(c)
        v.add_arg2(x0, y)
        return true
    }
    loop {
        let x0 = v_0
        if x0.op != OP_ARM64_SL_LCONST {
            break
        }
        let c = aux_int_to_int64(x0.aux_int)
        let y = x0.args[0]
        let x1 = v_1
        if not clobber_if_dead(x0) {
            break
        }
        v.reset(OP_ARM64_INVERT_FLAGS)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_CM_PSHIFT_LL, types::type_flags)
        v0.aux_int = int64_to_aux_int(c)
        v0.add_arg2(x1, y)
        v.add_arg(v0)
        return true
    }
    loop {
        let x0 = v_0
        let x1 = v_1
        if x1.op != OP_ARM64_SR_LCONST {
            break
        }
        let c = aux_int_to_int64(x1.aux_int)
        let y = x1.args[0]
        if not clobber_if_dead(x1) {
            break
        }
        v.reset(OP_ARM64_CM_PSHIFT_RL)
        v.aux_int = int64_to_aux_int(c)
        v.add_arg2(x0, y)
        return true
    }
    loop {
        let x0 = v_0
        if x0.op != OP_ARM64_SR_LCONST {
            break
        }
        let c = aux_int_to_int64(x0.aux_int)
        let y = x0.args[0]
        let x1 = v_1
        if not clobber_if_dead(x0) {
            break
        }
        v.reset(OP_ARM64_INVERT_FLAGS)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_CM_PSHIFT_RL, types::type_flags)
        v0.aux_int = int64_to_aux_int(c)
        v0.add_arg2(x1, y)
        v.add_arg(v0)
        return true
    }
    loop {
        let x0 = v_0
        let x1 = v_1
        if x1.op != OP_ARM64_SR_ACONST {
            break
        }
        let c = aux_int_to_int64(x1.aux_int)
        let y = x1.args[0]
        if not clobber_if_dead(x1) {
            break
        }
        v.reset(OP_ARM64_CM_PSHIFT_RA)
        v.aux_int = int64_to_aux_int(c)
        v.add_arg2(x0, y)
        return true
    }
    loop {
        let x0 = v_0
        if x0.op != OP_ARM64_SR_ACONST {
            break
        }
        let c = aux_int_to_int64(x0.aux_int)
        let y = x0.args[0]
        let x1 = v_1
        if not clobber_if_dead(x0) {
            break
        }
        v.reset(OP_ARM64_INVERT_FLAGS)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_CM_PSHIFT_RA, types::type_flags)
        v0.aux_int = int64_to_aux_int(c)
        v0.add_arg2(x1, y)
        v.add_arg(v0)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_cmpw cmd/compile/internal/ssa.rewriteValueARM64_OpARM64CMPW
function rewrite_value_arm64_op_arm64_cmpw(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        v.reset(OP_ARM64_CMP_WCONST)
        v.aux_int = int32_to_aux_int(c as int32)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let x = v_1
        v.reset(OP_ARM64_INVERT_FLAGS)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_CMP_WCONST, types::type_flags)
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
        v.reset(OP_ARM64_INVERT_FLAGS)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_CMPW, types::type_flags)
        v0.add_arg2(y, x)
        v.add_arg(v0)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_cmp_wconst cmd/compile/internal/ssa.rewriteValueARM64_OpARM64CMPWconst
function rewrite_value_arm64_op_arm64_cmp_wconst(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let c = aux_int_to_int32(v.aux_int)
        let y = v_0
        if not (c < 0 and c != -1 << 31) {
            break
        }
        v.reset(OP_ARM64_CMN_WCONST)
        v.aux_int = int32_to_aux_int(-c)
        v.add_arg(y)
        return true
    }
    loop {
        let y = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_ARM64_MOV_DCONST {
            break
        }
        let x = aux_int_to_int64(v_0.aux_int)
        v.reset(OP_ARM64_FLAG_CONSTANT)
        v.aux_int = flag_constant_to_aux_int(sub_flags32(x as int32, y))
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_ARM64_MOVB_UREG or not (0xff < c) {
            break
        }
        v.reset(OP_ARM64_FLAG_CONSTANT)
        v.aux_int = flag_constant_to_aux_int(sub_flags64(0, 1))
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_ARM64_MOVH_UREG or not (0xffff < c) {
            break
        }
        v.reset(OP_ARM64_FLAG_CONSTANT)
        v.aux_int = flag_constant_to_aux_int(sub_flags64(0, 1))
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_cm_pconst cmd/compile/internal/ssa.rewriteValueARM64_OpARM64CMPconst
function rewrite_value_arm64_op_arm64_cm_pconst(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let c = aux_int_to_int64(v.aux_int)
        let y = v_0
        if not (c < 0 and c != -1 << 63) {
            break
        }
        v.reset(OP_ARM64_CM_NCONST)
        v.aux_int = int64_to_aux_int(-c)
        v.add_arg(y)
        return true
    }
    loop {
        let y = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_MOV_DCONST {
            break
        }
        let x = aux_int_to_int64(v_0.aux_int)
        v.reset(OP_ARM64_FLAG_CONSTANT)
        v.aux_int = flag_constant_to_aux_int(sub_flags64(x, y))
        return true
    }
    loop {
        let c = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_MOVB_UREG or not (0xff < c) {
            break
        }
        v.reset(OP_ARM64_FLAG_CONSTANT)
        v.aux_int = flag_constant_to_aux_int(sub_flags64(0, 1))
        return true
    }
    loop {
        let c = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_MOVH_UREG or not (0xffff < c) {
            break
        }
        v.reset(OP_ARM64_FLAG_CONSTANT)
        v.aux_int = flag_constant_to_aux_int(sub_flags64(0, 1))
        return true
    }
    loop {
        let c = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_MOVW_UREG or not (0xffffffff < c) {
            break
        }
        v.reset(OP_ARM64_FLAG_CONSTANT)
        v.aux_int = flag_constant_to_aux_int(sub_flags64(0, 1))
        return true
    }
    loop {
        let n = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_AN_DCONST {
            break
        }
        let m = aux_int_to_int64(v_0.aux_int)
        if not (0 <= m and m < n) {
            break
        }
        v.reset(OP_ARM64_FLAG_CONSTANT)
        v.aux_int = flag_constant_to_aux_int(sub_flags64(0, 1))
        return true
    }
    loop {
        let n = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_SR_LCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        if not (0 <= n and 0 < c and c <= 63 and 1 << ((64 - c) as uint64) <= n as uint64) {
            break
        }
        v.reset(OP_ARM64_FLAG_CONSTANT)
        v.aux_int = flag_constant_to_aux_int(sub_flags64(0, 1))
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_cm_pshift_ll cmd/compile/internal/ssa.rewriteValueARM64_OpARM64CMPshiftLL
function rewrite_value_arm64_op_arm64_cm_pshift_ll(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let d = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let x = v_1
        v.reset(OP_ARM64_INVERT_FLAGS)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_CM_PCONST, types::type_flags)
        v0.aux_int = int64_to_aux_int(c)
        let mutable v1 = b.new_value0(v.pos, OP_ARM64_SL_LCONST, x.type)
        v1.aux_int = int64_to_aux_int(d)
        v1.add_arg(x)
        v0.add_arg(v1)
        v.add_arg(v0)
        return true
    }
    loop {
        let d = aux_int_to_int64(v.aux_int)
        let x = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        v.reset(OP_ARM64_CM_PCONST)
        v.aux_int = int64_to_aux_int(((c as uint64) << (d as uint64)) as int64)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_cm_pshift_ra cmd/compile/internal/ssa.rewriteValueARM64_OpARM64CMPshiftRA
function rewrite_value_arm64_op_arm64_cm_pshift_ra(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let d = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let x = v_1
        v.reset(OP_ARM64_INVERT_FLAGS)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_CM_PCONST, types::type_flags)
        v0.aux_int = int64_to_aux_int(c)
        let mutable v1 = b.new_value0(v.pos, OP_ARM64_SR_ACONST, x.type)
        v1.aux_int = int64_to_aux_int(d)
        v1.add_arg(x)
        v0.add_arg(v1)
        v.add_arg(v0)
        return true
    }
    loop {
        let d = aux_int_to_int64(v.aux_int)
        let x = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        v.reset(OP_ARM64_CM_PCONST)
        v.aux_int = int64_to_aux_int(c >> (d as uint64))
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_cm_pshift_rl cmd/compile/internal/ssa.rewriteValueARM64_OpARM64CMPshiftRL
function rewrite_value_arm64_op_arm64_cm_pshift_rl(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let d = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let x = v_1
        v.reset(OP_ARM64_INVERT_FLAGS)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_CM_PCONST, types::type_flags)
        v0.aux_int = int64_to_aux_int(c)
        let mutable v1 = b.new_value0(v.pos, OP_ARM64_SR_LCONST, x.type)
        v1.aux_int = int64_to_aux_int(d)
        v1.add_arg(x)
        v0.add_arg(v1)
        v.add_arg(v0)
        return true
    }
    loop {
        let d = aux_int_to_int64(v.aux_int)
        let x = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        v.reset(OP_ARM64_CM_PCONST)
        v.aux_int = int64_to_aux_int(((c as uint64) >> (d as uint64)) as int64)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_csel cmd/compile/internal/ssa.rewriteValueARM64_OpARM64CSEL
function rewrite_value_arm64_op_arm64_csel(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let cc = aux_int_to_op(v.aux_int)
        if v_0.op != OP_ARM64_MOV_DCONST or aux_int_to_int64(v_0.aux_int) != -1 or v_1.op != OP_ARM64_MOV_DCONST or aux_int_to_int64(v_1.aux_int) != 0 {
            break
        }
        let flag = v_2
        v.reset(OP_ARM64_CSETM)
        v.aux_int = op_to_aux_int(cc)
        v.add_arg(flag)
        return true
    }
    loop {
        let cc = aux_int_to_op(v.aux_int)
        if v_0.op != OP_ARM64_MOV_DCONST or aux_int_to_int64(v_0.aux_int) != 0 or v_1.op != OP_ARM64_MOV_DCONST or aux_int_to_int64(v_1.aux_int) != -1 {
            break
        }
        let flag = v_2
        v.reset(OP_ARM64_CSETM)
        v.aux_int = op_to_aux_int(arm64_negate(cc))
        v.add_arg(flag)
        return true
    }
    loop {
        let cc = aux_int_to_op(v.aux_int)
        let x = v_0
        if v_1.op != OP_ARM64_MOV_DCONST or aux_int_to_int64(v_1.aux_int) != 0 {
            break
        }
        let flag = v_2
        v.reset(OP_ARM64_CSEL0)
        v.aux_int = op_to_aux_int(cc)
        v.add_arg2(x, flag)
        return true
    }
    loop {
        let cc = aux_int_to_op(v.aux_int)
        if v_0.op != OP_ARM64_MOV_DCONST or aux_int_to_int64(v_0.aux_int) != 0 {
            break
        }
        let y = v_1
        let flag = v_2
        v.reset(OP_ARM64_CSEL0)
        v.aux_int = op_to_aux_int(arm64_negate(cc))
        v.add_arg2(y, flag)
        return true
    }
    loop {
        let cc = aux_int_to_op(v.aux_int)
        let x = v_0
        if v_1.op != OP_ARM64_AD_DCONST or aux_int_to_int64(v_1.aux_int) != 1 {
            break
        }
        let a = v_1.args[0]
        let flag = v_2
        v.reset(OP_ARM64_CSINC)
        v.aux_int = op_to_aux_int(cc)
        v.add_arg3(x, a, flag)
        return true
    }
    loop {
        let cc = aux_int_to_op(v.aux_int)
        if v_0.op != OP_ARM64_AD_DCONST or aux_int_to_int64(v_0.aux_int) != 1 {
            break
        }
        let a = v_0.args[0]
        let x = v_1
        let flag = v_2
        v.reset(OP_ARM64_CSINC)
        v.aux_int = op_to_aux_int(arm64_negate(cc))
        v.add_arg3(x, a, flag)
        return true
    }
    loop {
        let cc = aux_int_to_op(v.aux_int)
        let x = v_0
        if v_1.op != OP_ARM64_MVN {
            break
        }
        let a = v_1.args[0]
        let flag = v_2
        v.reset(OP_ARM64_CSINV)
        v.aux_int = op_to_aux_int(cc)
        v.add_arg3(x, a, flag)
        return true
    }
    loop {
        let cc = aux_int_to_op(v.aux_int)
        if v_0.op != OP_ARM64_MVN {
            break
        }
        let a = v_0.args[0]
        let x = v_1
        let flag = v_2
        v.reset(OP_ARM64_CSINV)
        v.aux_int = op_to_aux_int(arm64_negate(cc))
        v.add_arg3(x, a, flag)
        return true
    }
    loop {
        let cc = aux_int_to_op(v.aux_int)
        let x = v_0
        if v_1.op != OP_ARM64_NEG {
            break
        }
        let a = v_1.args[0]
        let flag = v_2
        v.reset(OP_ARM64_CSNEG)
        v.aux_int = op_to_aux_int(cc)
        v.add_arg3(x, a, flag)
        return true
    }
    loop {
        let cc = aux_int_to_op(v.aux_int)
        if v_0.op != OP_ARM64_NEG {
            break
        }
        let a = v_0.args[0]
        let x = v_1
        let flag = v_2
        v.reset(OP_ARM64_CSNEG)
        v.aux_int = op_to_aux_int(arm64_negate(cc))
        v.add_arg3(x, a, flag)
        return true
    }
    loop {
        let cc = aux_int_to_op(v.aux_int)
        let x = v_0
        let y = v_1
        if v_2.op != OP_ARM64_INVERT_FLAGS {
            break
        }
        let cmp = v_2.args[0]
        v.reset(OP_ARM64_CSEL)
        v.aux_int = op_to_aux_int(arm64_invert(cc))
        v.add_arg3(x, y, cmp)
        return true
    }
    loop {
        let cc = aux_int_to_op(v.aux_int)
        let x = v_0
        let flag = v_2
        if not (cc_arm64_eval(cc, flag) > 0) {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let cc = aux_int_to_op(v.aux_int)
        let y = v_1
        let flag = v_2
        if not (cc_arm64_eval(cc, flag) < 0) {
            break
        }
        v.copy_of(y)
        return true
    }
    loop {
        let cc = aux_int_to_op(v.aux_int)
        let x = v_0
        let y = v_1
        if v_2.op != OP_ARM64_CMP_WCONST or aux_int_to_int32(v_2.aux_int) != 0 {
            break
        }
        let boolval = v_2.args[0]
        if not (cc == OP_ARM64_NOT_EQUAL and flag_arg(boolval) != nil) {
            break
        }
        v.reset(OP_ARM64_CSEL)
        v.aux_int = op_to_aux_int(boolval.op)
        v.add_arg3(x, y, flag_arg(boolval))
        return true
    }
    loop {
        let cc = aux_int_to_op(v.aux_int)
        let x = v_0
        let y = v_1
        if v_2.op != OP_ARM64_CMP_WCONST or aux_int_to_int32(v_2.aux_int) != 0 {
            break
        }
        let boolval = v_2.args[0]
        if not (cc == OP_ARM64_EQUAL and flag_arg(boolval) != nil) {
            break
        }
        v.reset(OP_ARM64_CSEL)
        v.aux_int = op_to_aux_int(arm64_negate(boolval.op))
        v.add_arg3(x, y, flag_arg(boolval))
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_csel0 cmd/compile/internal/ssa.rewriteValueARM64_OpARM64CSEL0
function rewrite_value_arm64_op_arm64_csel0(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let cc = aux_int_to_op(v.aux_int)
        let x = v_0
        if v_1.op != OP_ARM64_INVERT_FLAGS {
            break
        }
        let cmp = v_1.args[0]
        v.reset(OP_ARM64_CSEL0)
        v.aux_int = op_to_aux_int(arm64_invert(cc))
        v.add_arg2(x, cmp)
        return true
    }
    loop {
        let cc = aux_int_to_op(v.aux_int)
        let x = v_0
        let flag = v_1
        if not (cc_arm64_eval(cc, flag) > 0) {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let cc = aux_int_to_op(v.aux_int)
        let flag = v_1
        if not (cc_arm64_eval(cc, flag) < 0) {
            break
        }
        v.reset(OP_ARM64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(0)
        return true
    }
    loop {
        let cc = aux_int_to_op(v.aux_int)
        let x = v_0
        if v_1.op != OP_ARM64_CMP_WCONST or aux_int_to_int32(v_1.aux_int) != 0 {
            break
        }
        let boolval = v_1.args[0]
        if not (cc == OP_ARM64_NOT_EQUAL and flag_arg(boolval) != nil) {
            break
        }
        v.reset(OP_ARM64_CSEL0)
        v.aux_int = op_to_aux_int(boolval.op)
        v.add_arg2(x, flag_arg(boolval))
        return true
    }
    loop {
        let cc = aux_int_to_op(v.aux_int)
        let x = v_0
        if v_1.op != OP_ARM64_CMP_WCONST or aux_int_to_int32(v_1.aux_int) != 0 {
            break
        }
        let boolval = v_1.args[0]
        if not (cc == OP_ARM64_EQUAL and flag_arg(boolval) != nil) {
            break
        }
        v.reset(OP_ARM64_CSEL0)
        v.aux_int = op_to_aux_int(arm64_negate(boolval.op))
        v.add_arg2(x, flag_arg(boolval))
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_csetm cmd/compile/internal/ssa.rewriteValueARM64_OpARM64CSETM
function rewrite_value_arm64_op_arm64_csetm(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let cc = aux_int_to_op(v.aux_int)
        if v_0.op != OP_ARM64_INVERT_FLAGS {
            break
        }
        let cmp = v_0.args[0]
        v.reset(OP_ARM64_CSETM)
        v.aux_int = op_to_aux_int(arm64_invert(cc))
        v.add_arg(cmp)
        return true
    }
    loop {
        let cc = aux_int_to_op(v.aux_int)
        let flag = v_0
        if not (cc_arm64_eval(cc, flag) > 0) {
            break
        }
        v.reset(OP_ARM64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(-1)
        return true
    }
    loop {
        let cc = aux_int_to_op(v.aux_int)
        let flag = v_0
        if not (cc_arm64_eval(cc, flag) < 0) {
            break
        }
        v.reset(OP_ARM64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(0)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_csinc cmd/compile/internal/ssa.rewriteValueARM64_OpARM64CSINC
function rewrite_value_arm64_op_arm64_csinc(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let cc = aux_int_to_op(v.aux_int)
        let x = v_0
        let y = v_1
        if v_2.op != OP_ARM64_INVERT_FLAGS {
            break
        }
        let cmp = v_2.args[0]
        v.reset(OP_ARM64_CSINC)
        v.aux_int = op_to_aux_int(arm64_invert(cc))
        v.add_arg3(x, y, cmp)
        return true
    }
    loop {
        let cc = aux_int_to_op(v.aux_int)
        let x = v_0
        let flag = v_2
        if not (cc_arm64_eval(cc, flag) > 0) {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let cc = aux_int_to_op(v.aux_int)
        let y = v_1
        let flag = v_2
        if not (cc_arm64_eval(cc, flag) < 0) {
            break
        }
        v.reset(OP_ARM64_AD_DCONST)
        v.aux_int = int64_to_aux_int(1)
        v.add_arg(y)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_csinv cmd/compile/internal/ssa.rewriteValueARM64_OpARM64CSINV
function rewrite_value_arm64_op_arm64_csinv(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let cc = aux_int_to_op(v.aux_int)
        let x = v_0
        let y = v_1
        if v_2.op != OP_ARM64_INVERT_FLAGS {
            break
        }
        let cmp = v_2.args[0]
        v.reset(OP_ARM64_CSINV)
        v.aux_int = op_to_aux_int(arm64_invert(cc))
        v.add_arg3(x, y, cmp)
        return true
    }
    loop {
        let cc = aux_int_to_op(v.aux_int)
        let x = v_0
        let flag = v_2
        if not (cc_arm64_eval(cc, flag) > 0) {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let cc = aux_int_to_op(v.aux_int)
        let y = v_1
        let flag = v_2
        if not (cc_arm64_eval(cc, flag) < 0) {
            break
        }
        v.reset(OP_NOT)
        v.add_arg(y)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_csneg cmd/compile/internal/ssa.rewriteValueARM64_OpARM64CSNEG
function rewrite_value_arm64_op_arm64_csneg(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let cc = aux_int_to_op(v.aux_int)
        let x = v_0
        let y = v_1
        if v_2.op != OP_ARM64_INVERT_FLAGS {
            break
        }
        let cmp = v_2.args[0]
        v.reset(OP_ARM64_CSNEG)
        v.aux_int = op_to_aux_int(arm64_invert(cc))
        v.add_arg3(x, y, cmp)
        return true
    }
    loop {
        let cc = aux_int_to_op(v.aux_int)
        let x = v_0
        let flag = v_2
        if not (cc_arm64_eval(cc, flag) > 0) {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let cc = aux_int_to_op(v.aux_int)
        let y = v_1
        let flag = v_2
        if not (cc_arm64_eval(cc, flag) < 0) {
            break
        }
        v.reset(OP_ARM64_NEG)
        v.add_arg(y)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_div cmd/compile/internal/ssa.rewriteValueARM64_OpARM64DIV
function rewrite_value_arm64_op_arm64_div(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let d = aux_int_to_int64(v_1.aux_int)
        if not (d != 0) {
            break
        }
        v.reset(OP_ARM64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(c / d)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_divw cmd/compile/internal/ssa.rewriteValueARM64_OpARM64DIVW
function rewrite_value_arm64_op_arm64_divw(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let d = aux_int_to_int64(v_1.aux_int)
        if not (d != 0) {
            break
        }
        v.reset(OP_ARM64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(((c as int32) / (d as int32)) as uint32 as int64)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_eon cmd/compile/internal/ssa.rewriteValueARM64_OpARM64EON
function rewrite_value_arm64_op_arm64_eon(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        v.reset(OP_ARM64_XO_RCONST)
        v.aux_int = int64_to_aux_int(~c)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x != v_1 {
            break
        }
        v.reset(OP_ARM64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(-1)
        return true
    }
    loop {
        let x0 = v_0
        let x1 = v_1
        if x1.op != OP_ARM64_SL_LCONST {
            break
        }
        let c = aux_int_to_int64(x1.aux_int)
        let y = x1.args[0]
        if not clobber_if_dead(x1) {
            break
        }
        v.reset(OP_ARM64_EO_NSHIFT_LL)
        v.aux_int = int64_to_aux_int(c)
        v.add_arg2(x0, y)
        return true
    }
    loop {
        let x0 = v_0
        let x1 = v_1
        if x1.op != OP_ARM64_SR_LCONST {
            break
        }
        let c = aux_int_to_int64(x1.aux_int)
        let y = x1.args[0]
        if not clobber_if_dead(x1) {
            break
        }
        v.reset(OP_ARM64_EO_NSHIFT_RL)
        v.aux_int = int64_to_aux_int(c)
        v.add_arg2(x0, y)
        return true
    }
    loop {
        let x0 = v_0
        let x1 = v_1
        if x1.op != OP_ARM64_SR_ACONST {
            break
        }
        let c = aux_int_to_int64(x1.aux_int)
        let y = x1.args[0]
        if not clobber_if_dead(x1) {
            break
        }
        v.reset(OP_ARM64_EO_NSHIFT_RA)
        v.aux_int = int64_to_aux_int(c)
        v.add_arg2(x0, y)
        return true
    }
    loop {
        let x0 = v_0
        let x1 = v_1
        if x1.op != OP_ARM64_RO_RCONST {
            break
        }
        let c = aux_int_to_int64(x1.aux_int)
        let y = x1.args[0]
        if not clobber_if_dead(x1) {
            break
        }
        v.reset(OP_ARM64_EO_NSHIFT_RO)
        v.aux_int = int64_to_aux_int(c)
        v.add_arg2(x0, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_eo_nshift_ll cmd/compile/internal/ssa.rewriteValueARM64_OpARM64EONshiftLL
function rewrite_value_arm64_op_arm64_eo_nshift_ll(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let d = aux_int_to_int64(v.aux_int)
        let x = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        v.reset(OP_ARM64_XO_RCONST)
        v.aux_int = int64_to_aux_int(~(((c as uint64) << (d as uint64)) as int64))
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_SL_LCONST or aux_int_to_int64(v_0.aux_int) != c {
            break
        }
        let x = v_0.args[0]
        if x != v_1 {
            break
        }
        v.reset(OP_ARM64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(-1)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_eo_nshift_ra cmd/compile/internal/ssa.rewriteValueARM64_OpARM64EONshiftRA
function rewrite_value_arm64_op_arm64_eo_nshift_ra(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let d = aux_int_to_int64(v.aux_int)
        let x = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        v.reset(OP_ARM64_XO_RCONST)
        v.aux_int = int64_to_aux_int(~(c >> (d as uint64)))
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_SR_ACONST or aux_int_to_int64(v_0.aux_int) != c {
            break
        }
        let x = v_0.args[0]
        if x != v_1 {
            break
        }
        v.reset(OP_ARM64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(-1)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_eo_nshift_rl cmd/compile/internal/ssa.rewriteValueARM64_OpARM64EONshiftRL
function rewrite_value_arm64_op_arm64_eo_nshift_rl(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let d = aux_int_to_int64(v.aux_int)
        let x = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        v.reset(OP_ARM64_XO_RCONST)
        v.aux_int = int64_to_aux_int(~(((c as uint64) >> (d as uint64)) as int64))
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_SR_LCONST or aux_int_to_int64(v_0.aux_int) != c {
            break
        }
        let x = v_0.args[0]
        if x != v_1 {
            break
        }
        v.reset(OP_ARM64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(-1)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_eo_nshift_ro cmd/compile/internal/ssa.rewriteValueARM64_OpARM64EONshiftRO
function rewrite_value_arm64_op_arm64_eo_nshift_ro(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let d = aux_int_to_int64(v.aux_int)
        let x = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        v.reset(OP_ARM64_XO_RCONST)
        v.aux_int = int64_to_aux_int(~rotate_right64(c, d))
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_RO_RCONST or aux_int_to_int64(v_0.aux_int) != c {
            break
        }
        let x = v_0.args[0]
        if x != v_1 {
            break
        }
        v.reset(OP_ARM64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(-1)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_equal cmd/compile/internal/ssa.rewriteValueARM64_OpARM64Equal
function rewrite_value_arm64_op_arm64_equal(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        if v_0.op != OP_ARM64_CM_PCONST or aux_int_to_int64(v_0.aux_int) != 0 {
            break
        }
        let z = v_0.args[0]
        if z.op != OP_ARM64_AND {
            break
        }
        let y = z.args[1]
        let x = z.args[0]
        if not (z.uses == 1) {
            break
        }
        v.reset(OP_ARM64_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_TST, types::type_flags)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_CMP_WCONST or aux_int_to_int32(v_0.aux_int) != 0 {
            break
        }
        let x = v_0.args[0]
        if x.op != OP_ARM64_AN_DCONST {
            break
        }
        let c = aux_int_to_int64(x.aux_int)
        let y = x.args[0]
        if not (x.uses == 1) {
            break
        }
        v.reset(OP_ARM64_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_TST_WCONST, types::type_flags)
        v0.aux_int = int32_to_aux_int(c as int32)
        v0.add_arg(y)
        v.add_arg(v0)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_CMP_WCONST or aux_int_to_int32(v_0.aux_int) != 0 {
            break
        }
        let z = v_0.args[0]
        if z.op != OP_ARM64_AND {
            break
        }
        let y = z.args[1]
        let x = z.args[0]
        if not (z.uses == 1) {
            break
        }
        v.reset(OP_ARM64_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_TSTW, types::type_flags)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_CM_PCONST or aux_int_to_int64(v_0.aux_int) != 0 {
            break
        }
        let x = v_0.args[0]
        if x.op != OP_ARM64_AN_DCONST {
            break
        }
        let c = aux_int_to_int64(x.aux_int)
        let y = x.args[0]
        if not (x.uses == 1) {
            break
        }
        v.reset(OP_ARM64_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_TS_TCONST, types::type_flags)
        v0.aux_int = int64_to_aux_int(c)
        v0.add_arg(y)
        v.add_arg(v0)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_CMP {
            break
        }
        _ = v_0.args[1]
        let x = v_0.args[0]
        let z = v_0.args[1]
        if z.op != OP_ARM64_NEG {
            break
        }
        let y = z.args[0]
        if not (z.uses == 1) {
            break
        }
        v.reset(OP_ARM64_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_CMN, types::type_flags)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_CMPW {
            break
        }
        _ = v_0.args[1]
        let x = v_0.args[0]
        let z = v_0.args[1]
        if z.op != OP_ARM64_NEG {
            break
        }
        let y = z.args[0]
        if not (z.uses == 1) {
            break
        }
        v.reset(OP_ARM64_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_CMNW, types::type_flags)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_CM_PCONST or aux_int_to_int64(v_0.aux_int) != 0 {
            break
        }
        let x = v_0.args[0]
        if x.op != OP_ARM64_AD_DCONST {
            break
        }
        let c = aux_int_to_int64(x.aux_int)
        let y = x.args[0]
        if not (x.uses == 1) {
            break
        }
        v.reset(OP_ARM64_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_CM_NCONST, types::type_flags)
        v0.aux_int = int64_to_aux_int(c)
        v0.add_arg(y)
        v.add_arg(v0)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_CMP_WCONST or aux_int_to_int32(v_0.aux_int) != 0 {
            break
        }
        let x = v_0.args[0]
        if x.op != OP_ARM64_AD_DCONST {
            break
        }
        let c = aux_int_to_int64(x.aux_int)
        let y = x.args[0]
        if not (x.uses == 1) {
            break
        }
        v.reset(OP_ARM64_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_CMN_WCONST, types::type_flags)
        v0.aux_int = int32_to_aux_int(c as int32)
        v0.add_arg(y)
        v.add_arg(v0)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_CM_PCONST or aux_int_to_int64(v_0.aux_int) != 0 {
            break
        }
        let z = v_0.args[0]
        if z.op != OP_ARM64_ADD {
            break
        }
        let y = z.args[1]
        let x = z.args[0]
        if not (z.uses == 1) {
            break
        }
        v.reset(OP_ARM64_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_CMN, types::type_flags)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_CMP_WCONST or aux_int_to_int32(v_0.aux_int) != 0 {
            break
        }
        let z = v_0.args[0]
        if z.op != OP_ARM64_ADD {
            break
        }
        let y = z.args[1]
        let x = z.args[0]
        if not (z.uses == 1) {
            break
        }
        v.reset(OP_ARM64_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_CMNW, types::type_flags)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_CM_PCONST or aux_int_to_int64(v_0.aux_int) != 0 {
            break
        }
        let z = v_0.args[0]
        if z.op != OP_ARM64_MADD {
            break
        }
        let y = z.args[2]
        let a = z.args[0]
        let x = z.args[1]
        if not (z.uses == 1) {
            break
        }
        v.reset(OP_ARM64_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_CMN, types::type_flags)
        let mutable v1 = b.new_value0(v.pos, OP_ARM64_MUL, x.type)
        v1.add_arg2(x, y)
        v0.add_arg2(a, v1)
        v.add_arg(v0)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_CM_PCONST or aux_int_to_int64(v_0.aux_int) != 0 {
            break
        }
        let z = v_0.args[0]
        if z.op != OP_ARM64_MSUB {
            break
        }
        let y = z.args[2]
        let a = z.args[0]
        let x = z.args[1]
        if not (z.uses == 1) {
            break
        }
        v.reset(OP_ARM64_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_CMP, types::type_flags)
        let mutable v1 = b.new_value0(v.pos, OP_ARM64_MUL, x.type)
        v1.add_arg2(x, y)
        v0.add_arg2(a, v1)
        v.add_arg(v0)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_CMP_WCONST or aux_int_to_int32(v_0.aux_int) != 0 {
            break
        }
        let z = v_0.args[0]
        if z.op != OP_ARM64_MADDW {
            break
        }
        let y = z.args[2]
        let a = z.args[0]
        let x = z.args[1]
        if not (z.uses == 1) {
            break
        }
        v.reset(OP_ARM64_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_CMNW, types::type_flags)
        let mutable v1 = b.new_value0(v.pos, OP_ARM64_MULW, x.type)
        v1.add_arg2(x, y)
        v0.add_arg2(a, v1)
        v.add_arg(v0)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_CMP_WCONST or aux_int_to_int32(v_0.aux_int) != 0 {
            break
        }
        let z = v_0.args[0]
        if z.op != OP_ARM64_MSUBW {
            break
        }
        let y = z.args[2]
        let a = z.args[0]
        let x = z.args[1]
        if not (z.uses == 1) {
            break
        }
        v.reset(OP_ARM64_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_CMPW, types::type_flags)
        let mutable v1 = b.new_value0(v.pos, OP_ARM64_MULW, x.type)
        v1.add_arg2(x, y)
        v0.add_arg2(a, v1)
        v.add_arg(v0)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_FLAG_CONSTANT {
            break
        }
        let fc = aux_int_to_flag_constant(v_0.aux_int)
        v.reset(OP_ARM64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(b2i(fc.eq()))
        return true
    }
    loop {
        if v_0.op != OP_ARM64_INVERT_FLAGS {
            break
        }
        let x = v_0.args[0]
        v.reset(OP_ARM64_EQUAL)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_faddd cmd/compile/internal/ssa.rewriteValueARM64_OpARM64FADDD
function rewrite_value_arm64_op_arm64_faddd(mutable v: &Value) -> boolean {
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let mutable a = v_0
                if v_1.op != OP_ARM64_FMULD {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let y = v_1.args[1]
                let x = v_1.args[0]
                if not a.block.func.use_fma(v) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_ARM64_FMADDD)
                v.add_arg3(a, x, y)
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
                let mutable a = v_0
                if v_1.op != OP_ARM64_FNMULD {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let y = v_1.args[1]
                let x = v_1.args[0]
                if not a.block.func.use_fma(v) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_ARM64_FMSUBD)
                v.add_arg3(a, x, y)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_fadds cmd/compile/internal/ssa.rewriteValueARM64_OpARM64FADDS
function rewrite_value_arm64_op_arm64_fadds(mutable v: &Value) -> boolean {
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let mutable a = v_0
                if v_1.op != OP_ARM64_FMULS {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let y = v_1.args[1]
                let x = v_1.args[0]
                if not a.block.func.use_fma(v) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_ARM64_FMADDS)
                v.add_arg3(a, x, y)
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
                let mutable a = v_0
                if v_1.op != OP_ARM64_FNMULS {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let y = v_1.args[1]
                let x = v_1.args[0]
                if not a.block.func.use_fma(v) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_ARM64_FMSUBS)
                v.add_arg3(a, x, y)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_fcmpd cmd/compile/internal/ssa.rewriteValueARM64_OpARM64FCMPD
function rewrite_value_arm64_op_arm64_fcmpd(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        if v_1.op != OP_ARM64_FMOV_DCONST or aux_int_to_float64(v_1.aux_int) != 0 {
            break
        }
        v.reset(OP_ARM64_FCMPD0)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_FMOV_DCONST or aux_int_to_float64(v_0.aux_int) != 0 {
            break
        }
        let x = v_1
        v.reset(OP_ARM64_INVERT_FLAGS)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_FCMPD0, types::type_flags)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_fcmps cmd/compile/internal/ssa.rewriteValueARM64_OpARM64FCMPS
function rewrite_value_arm64_op_arm64_fcmps(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        if v_1.op != OP_ARM64_FMOV_SCONST or aux_int_to_float64(v_1.aux_int) != 0 {
            break
        }
        v.reset(OP_ARM64_FCMPS0)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_FMOV_SCONST or aux_int_to_float64(v_0.aux_int) != 0 {
            break
        }
        let x = v_1
        v.reset(OP_ARM64_INVERT_FLAGS)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_FCMPS0, types::type_flags)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_fcvtds cmd/compile/internal/ssa.rewriteValueARM64_OpARM64FCVTDS
function rewrite_value_arm64_op_arm64_fcvtds(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP_ARM64_FABSD {
            break
        }
        let v_0_0 = v_0.args[0]
        if v_0_0.op != OP_ARM64_FCVTSD {
            break
        }
        let x = v_0_0.args[0]
        v.reset(OP_ARM64_FABSS)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_FSQRTD {
            break
        }
        let v_0_0 = v_0.args[0]
        if v_0_0.op != OP_ARM64_FCVTSD {
            break
        }
        let x = v_0_0.args[0]
        v.reset(OP_ARM64_FSQRTS)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_FRINTPD {
            break
        }
        let v_0_0 = v_0.args[0]
        if v_0_0.op != OP_ARM64_FCVTSD {
            break
        }
        let x = v_0_0.args[0]
        v.reset(OP_ARM64_FRINTPS)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_FRINTMD {
            break
        }
        let v_0_0 = v_0.args[0]
        if v_0_0.op != OP_ARM64_FCVTSD {
            break
        }
        let x = v_0_0.args[0]
        v.reset(OP_ARM64_FRINTMS)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_FRINTAD {
            break
        }
        let v_0_0 = v_0.args[0]
        if v_0_0.op != OP_ARM64_FCVTSD {
            break
        }
        let x = v_0_0.args[0]
        v.reset(OP_ARM64_FRINTAS)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_FRINTND {
            break
        }
        let v_0_0 = v_0.args[0]
        if v_0_0.op != OP_ARM64_FCVTSD {
            break
        }
        let x = v_0_0.args[0]
        v.reset(OP_ARM64_FRINTNS)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_FRINTZD {
            break
        }
        let v_0_0 = v_0.args[0]
        if v_0_0.op != OP_ARM64_FCVTSD {
            break
        }
        let x = v_0_0.args[0]
        v.reset(OP_ARM64_FRINTZS)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_fldpq cmd/compile/internal/ssa.rewriteValueARM64_OpARM64FLDPQ
function rewrite_value_arm64_op_arm64_fldpq(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let b = v.block
    let config = b.func.config
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_ARM64_AD_DCONST {
            break
        }
        let off2 = aux_int_to_int64(v_0.aux_int)
        let ptr = v_0.args[0]
        let mem = v_1
        if not (is32_bit((off1 as int64) + off2) and (ptr.op != OP_SB or not config.ctxt_field.flag_dynlink)) {
            break
        }
        v.reset(OP_ARM64_FLDPQ)
        v.aux_int = int32_to_aux_int(off1 + (off2 as int32))
        v.aux = sym_to_aux(sym)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP_ARM64_MOV_DADDR {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let ptr = v_0.args[0]
        let mem = v_1
        if not (can_merge_sym(sym1, sym2) and is32_bit((off1 as int64) + (off2 as int64)) and (ptr.op != OP_SB or not config.ctxt_field.flag_dynlink)) {
            break
        }
        v.reset(OP_ARM64_FLDPQ)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg2(ptr, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_fmov_dfpgp cmd/compile/internal/ssa.rewriteValueARM64_OpARM64FMOVDfpgp
function rewrite_value_arm64_op_arm64_fmov_dfpgp(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let t = v.type
        if v_0.op != OP_ARG {
            break
        }
        let off = aux_int_to_int32(v_0.aux_int)
        let sym = aux_to_sym(v_0.aux)
        b = b.func.entry
        let mutable v0 = b.new_value0(v.pos, OP_ARG, t)
        v.copy_of(v0)
        v0.aux_int = int32_to_aux_int(off)
        v0.aux = sym_to_aux(sym)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_fmov_dgpfp cmd/compile/internal/ssa.rewriteValueARM64_OpARM64FMOVDgpfp
function rewrite_value_arm64_op_arm64_fmov_dgpfp(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let t = v.type
        if v_0.op != OP_ARG {
            break
        }
        let off = aux_int_to_int32(v_0.aux_int)
        let sym = aux_to_sym(v_0.aux)
        b = b.func.entry
        let mutable v0 = b.new_value0(v.pos, OP_ARG, t)
        v.copy_of(v0)
        v0.aux_int = int32_to_aux_int(off)
        v0.aux = sym_to_aux(sym)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_fmov_dload cmd/compile/internal/ssa.rewriteValueARM64_OpARM64FMOVDload
function rewrite_value_arm64_op_arm64_fmov_dload(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let b = v.block
    let config = b.func.config
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_ARM64_MOV_DSTORE or aux_int_to_int32(v_1.aux_int) != off or aux_to_sym(v_1.aux) != sym {
            break
        }
        let val = v_1.args[1]
        if ptr != v_1.args[0] {
            break
        }
        v.reset(OP_ARM64_FMOV_DGPFP)
        v.add_arg(val)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_ARM64_AD_DCONST {
            break
        }
        let off2 = aux_int_to_int64(v_0.aux_int)
        let ptr = v_0.args[0]
        let mem = v_1
        if not (is32_bit((off1 as int64) + off2) and (ptr.op != OP_SB or not config.ctxt_field.flag_dynlink)) {
            break
        }
        v.reset(OP_ARM64_FMOV_DLOAD)
        v.aux_int = int32_to_aux_int(off1 + (off2 as int32))
        v.aux = sym_to_aux(sym)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_ARM64_ADD {
            break
        }
        let idx = v_0.args[1]
        let ptr = v_0.args[0]
        let mem = v_1
        if not (off == 0 and sym == nil) {
            break
        }
        v.reset(OP_ARM64_FMOV_DLOADIDX)
        v.add_arg3(ptr, idx, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_ARM64_AD_DSHIFT_LL or aux_int_to_int64(v_0.aux_int) != 3 {
            break
        }
        let idx = v_0.args[1]
        let ptr = v_0.args[0]
        let mem = v_1
        if not (off == 0 and sym == nil) {
            break
        }
        v.reset(OP_ARM64_FMOV_DLOADIDX8)
        v.add_arg3(ptr, idx, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP_ARM64_MOV_DADDR {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let ptr = v_0.args[0]
        let mem = v_1
        if not (can_merge_sym(sym1, sym2) and is32_bit((off1 as int64) + (off2 as int64)) and (ptr.op != OP_SB or not config.ctxt_field.flag_dynlink)) {
            break
        }
        v.reset(OP_ARM64_FMOV_DLOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg2(ptr, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_fmov_dloadidx cmd/compile/internal/ssa.rewriteValueARM64_OpARM64FMOVDloadidx
function rewrite_value_arm64_op_arm64_fmov_dloadidx(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let ptr = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        let mem = v_2
        if not is32_bit(c) {
            break
        }
        v.reset(OP_ARM64_FMOV_DLOAD)
        v.aux_int = int32_to_aux_int(c as int32)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let ptr = v_1
        let mem = v_2
        if not is32_bit(c) {
            break
        }
        v.reset(OP_ARM64_FMOV_DLOAD)
        v.aux_int = int32_to_aux_int(c as int32)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let ptr = v_0
        if v_1.op != OP_ARM64_SL_LCONST or aux_int_to_int64(v_1.aux_int) != 3 {
            break
        }
        let idx = v_1.args[0]
        let mem = v_2
        v.reset(OP_ARM64_FMOV_DLOADIDX8)
        v.add_arg3(ptr, idx, mem)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_SL_LCONST or aux_int_to_int64(v_0.aux_int) != 3 {
            break
        }
        let idx = v_0.args[0]
        let ptr = v_1
        let mem = v_2
        v.reset(OP_ARM64_FMOV_DLOADIDX8)
        v.add_arg3(ptr, idx, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_fmov_dloadidx8 cmd/compile/internal/ssa.rewriteValueARM64_OpARM64FMOVDloadidx8
function rewrite_value_arm64_op_arm64_fmov_dloadidx8(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let ptr = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        let mem = v_2
        if not is32_bit(c << 3) {
            break
        }
        v.reset(OP_ARM64_FMOV_DLOAD)
        v.aux_int = int32_to_aux_int((c as int32) << 3)
        v.add_arg2(ptr, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_fmov_dstore cmd/compile/internal/ssa.rewriteValueARM64_OpARM64FMOVDstore
function rewrite_value_arm64_op_arm64_fmov_dstore(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let b = v.block
    let config = b.func.config
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_ARM64_FMOV_DGPFP {
            break
        }
        let val = v_1.args[0]
        let mem = v_2
        v.reset(OP_ARM64_MOV_DSTORE)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, val, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_ARM64_AD_DCONST {
            break
        }
        let off2 = aux_int_to_int64(v_0.aux_int)
        let ptr = v_0.args[0]
        let val = v_1
        let mem = v_2
        if not (is32_bit((off1 as int64) + off2) and (ptr.op != OP_SB or not config.ctxt_field.flag_dynlink)) {
            break
        }
        v.reset(OP_ARM64_FMOV_DSTORE)
        v.aux_int = int32_to_aux_int(off1 + (off2 as int32))
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, val, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_ARM64_ADD {
            break
        }
        let idx = v_0.args[1]
        let ptr = v_0.args[0]
        let val = v_1
        let mem = v_2
        if not (off == 0 and sym == nil) {
            break
        }
        v.reset(OP_ARM64_FMOV_DSTOREIDX)
        v.add_arg4(ptr, idx, val, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_ARM64_AD_DSHIFT_LL or aux_int_to_int64(v_0.aux_int) != 3 {
            break
        }
        let idx = v_0.args[1]
        let ptr = v_0.args[0]
        let val = v_1
        let mem = v_2
        if not (off == 0 and sym == nil) {
            break
        }
        v.reset(OP_ARM64_FMOV_DSTOREIDX8)
        v.add_arg4(ptr, idx, val, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP_ARM64_MOV_DADDR {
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
        v.reset(OP_ARM64_FMOV_DSTORE)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg3(ptr, val, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_fmov_dstoreidx cmd/compile/internal/ssa.rewriteValueARM64_OpARM64FMOVDstoreidx
function rewrite_value_arm64_op_arm64_fmov_dstoreidx(mutable v: &Value) -> boolean {
    let v_3 = v.args[3]
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let ptr = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        let val = v_2
        let mem = v_3
        if not is32_bit(c) {
            break
        }
        v.reset(OP_ARM64_FMOV_DSTORE)
        v.aux_int = int32_to_aux_int(c as int32)
        v.add_arg3(ptr, val, mem)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let idx = v_1
        let val = v_2
        let mem = v_3
        if not is32_bit(c) {
            break
        }
        v.reset(OP_ARM64_FMOV_DSTORE)
        v.aux_int = int32_to_aux_int(c as int32)
        v.add_arg3(idx, val, mem)
        return true
    }
    loop {
        let ptr = v_0
        if v_1.op != OP_ARM64_SL_LCONST or aux_int_to_int64(v_1.aux_int) != 3 {
            break
        }
        let idx = v_1.args[0]
        let val = v_2
        let mem = v_3
        v.reset(OP_ARM64_FMOV_DSTOREIDX8)
        v.add_arg4(ptr, idx, val, mem)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_SL_LCONST or aux_int_to_int64(v_0.aux_int) != 3 {
            break
        }
        let idx = v_0.args[0]
        let ptr = v_1
        let val = v_2
        let mem = v_3
        v.reset(OP_ARM64_FMOV_DSTOREIDX8)
        v.add_arg4(ptr, idx, val, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_fmov_dstoreidx8 cmd/compile/internal/ssa.rewriteValueARM64_OpARM64FMOVDstoreidx8
function rewrite_value_arm64_op_arm64_fmov_dstoreidx8(mutable v: &Value) -> boolean {
    let v_3 = v.args[3]
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let ptr = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        let val = v_2
        let mem = v_3
        if not is32_bit(c << 3) {
            break
        }
        v.reset(OP_ARM64_FMOV_DSTORE)
        v.aux_int = int32_to_aux_int((c as int32) << 3)
        v.add_arg3(ptr, val, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_fmov_qload cmd/compile/internal/ssa.rewriteValueARM64_OpARM64FMOVQload
function rewrite_value_arm64_op_arm64_fmov_qload(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let b = v.block
    let config = b.func.config
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_ARM64_AD_DCONST {
            break
        }
        let off2 = aux_int_to_int64(v_0.aux_int)
        let ptr = v_0.args[0]
        let mem = v_1
        if not (is32_bit((off1 as int64) + off2) and (ptr.op != OP_SB or not config.ctxt_field.flag_dynlink)) {
            break
        }
        v.reset(OP_ARM64_FMOV_QLOAD)
        v.aux_int = int32_to_aux_int(off1 + (off2 as int32))
        v.aux = sym_to_aux(sym)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP_ARM64_MOV_DADDR {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let ptr = v_0.args[0]
        let mem = v_1
        if not (can_merge_sym(sym1, sym2) and is32_bit((off1 as int64) + (off2 as int64)) and (ptr.op != OP_SB or not config.ctxt_field.flag_dynlink)) {
            break
        }
        v.reset(OP_ARM64_FMOV_QLOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg2(ptr, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_fmov_qstore cmd/compile/internal/ssa.rewriteValueARM64_OpARM64FMOVQstore
function rewrite_value_arm64_op_arm64_fmov_qstore(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let b = v.block
    let config = b.func.config
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_ARM64_AD_DCONST {
            break
        }
        let off2 = aux_int_to_int64(v_0.aux_int)
        let ptr = v_0.args[0]
        let val = v_1
        let mem = v_2
        if not (is32_bit((off1 as int64) + off2) and (ptr.op != OP_SB or not config.ctxt_field.flag_dynlink)) {
            break
        }
        v.reset(OP_ARM64_FMOV_QSTORE)
        v.aux_int = int32_to_aux_int(off1 + (off2 as int32))
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, val, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP_ARM64_MOV_DADDR {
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
        v.reset(OP_ARM64_FMOV_QSTORE)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg3(ptr, val, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_fmov_sload cmd/compile/internal/ssa.rewriteValueARM64_OpARM64FMOVSload
function rewrite_value_arm64_op_arm64_fmov_sload(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let b = v.block
    let config = b.func.config
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_ARM64_MOV_WSTORE or aux_int_to_int32(v_1.aux_int) != off or aux_to_sym(v_1.aux) != sym {
            break
        }
        let val = v_1.args[1]
        if ptr != v_1.args[0] {
            break
        }
        v.reset(OP_ARM64_FMOV_SGPFP)
        v.add_arg(val)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_ARM64_AD_DCONST {
            break
        }
        let off2 = aux_int_to_int64(v_0.aux_int)
        let ptr = v_0.args[0]
        let mem = v_1
        if not (is32_bit((off1 as int64) + off2) and (ptr.op != OP_SB or not config.ctxt_field.flag_dynlink)) {
            break
        }
        v.reset(OP_ARM64_FMOV_SLOAD)
        v.aux_int = int32_to_aux_int(off1 + (off2 as int32))
        v.aux = sym_to_aux(sym)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_ARM64_ADD {
            break
        }
        let idx = v_0.args[1]
        let ptr = v_0.args[0]
        let mem = v_1
        if not (off == 0 and sym == nil) {
            break
        }
        v.reset(OP_ARM64_FMOV_SLOADIDX)
        v.add_arg3(ptr, idx, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_ARM64_AD_DSHIFT_LL or aux_int_to_int64(v_0.aux_int) != 2 {
            break
        }
        let idx = v_0.args[1]
        let ptr = v_0.args[0]
        let mem = v_1
        if not (off == 0 and sym == nil) {
            break
        }
        v.reset(OP_ARM64_FMOV_SLOADIDX4)
        v.add_arg3(ptr, idx, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP_ARM64_MOV_DADDR {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let ptr = v_0.args[0]
        let mem = v_1
        if not (can_merge_sym(sym1, sym2) and is32_bit((off1 as int64) + (off2 as int64)) and (ptr.op != OP_SB or not config.ctxt_field.flag_dynlink)) {
            break
        }
        v.reset(OP_ARM64_FMOV_SLOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg2(ptr, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_fmov_sloadidx cmd/compile/internal/ssa.rewriteValueARM64_OpARM64FMOVSloadidx
function rewrite_value_arm64_op_arm64_fmov_sloadidx(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let ptr = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        let mem = v_2
        if not is32_bit(c) {
            break
        }
        v.reset(OP_ARM64_FMOV_SLOAD)
        v.aux_int = int32_to_aux_int(c as int32)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let ptr = v_1
        let mem = v_2
        if not is32_bit(c) {
            break
        }
        v.reset(OP_ARM64_FMOV_SLOAD)
        v.aux_int = int32_to_aux_int(c as int32)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let ptr = v_0
        if v_1.op != OP_ARM64_SL_LCONST or aux_int_to_int64(v_1.aux_int) != 2 {
            break
        }
        let idx = v_1.args[0]
        let mem = v_2
        v.reset(OP_ARM64_FMOV_SLOADIDX4)
        v.add_arg3(ptr, idx, mem)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_SL_LCONST or aux_int_to_int64(v_0.aux_int) != 2 {
            break
        }
        let idx = v_0.args[0]
        let ptr = v_1
        let mem = v_2
        v.reset(OP_ARM64_FMOV_SLOADIDX4)
        v.add_arg3(ptr, idx, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_fmov_sloadidx4 cmd/compile/internal/ssa.rewriteValueARM64_OpARM64FMOVSloadidx4
function rewrite_value_arm64_op_arm64_fmov_sloadidx4(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let ptr = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        let mem = v_2
        if not is32_bit(c << 2) {
            break
        }
        v.reset(OP_ARM64_FMOV_SLOAD)
        v.aux_int = int32_to_aux_int((c as int32) << 2)
        v.add_arg2(ptr, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_fmov_sstore cmd/compile/internal/ssa.rewriteValueARM64_OpARM64FMOVSstore
function rewrite_value_arm64_op_arm64_fmov_sstore(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let b = v.block
    let config = b.func.config
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_ARM64_FMOV_SGPFP {
            break
        }
        let val = v_1.args[0]
        let mem = v_2
        v.reset(OP_ARM64_MOV_WSTORE)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, val, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_ARM64_AD_DCONST {
            break
        }
        let off2 = aux_int_to_int64(v_0.aux_int)
        let ptr = v_0.args[0]
        let val = v_1
        let mem = v_2
        if not (is32_bit((off1 as int64) + off2) and (ptr.op != OP_SB or not config.ctxt_field.flag_dynlink)) {
            break
        }
        v.reset(OP_ARM64_FMOV_SSTORE)
        v.aux_int = int32_to_aux_int(off1 + (off2 as int32))
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, val, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_ARM64_ADD {
            break
        }
        let idx = v_0.args[1]
        let ptr = v_0.args[0]
        let val = v_1
        let mem = v_2
        if not (off == 0 and sym == nil) {
            break
        }
        v.reset(OP_ARM64_FMOV_SSTOREIDX)
        v.add_arg4(ptr, idx, val, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_ARM64_AD_DSHIFT_LL or aux_int_to_int64(v_0.aux_int) != 2 {
            break
        }
        let idx = v_0.args[1]
        let ptr = v_0.args[0]
        let val = v_1
        let mem = v_2
        if not (off == 0 and sym == nil) {
            break
        }
        v.reset(OP_ARM64_FMOV_SSTOREIDX4)
        v.add_arg4(ptr, idx, val, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP_ARM64_MOV_DADDR {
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
        v.reset(OP_ARM64_FMOV_SSTORE)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg3(ptr, val, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_fmov_sstoreidx cmd/compile/internal/ssa.rewriteValueARM64_OpARM64FMOVSstoreidx
function rewrite_value_arm64_op_arm64_fmov_sstoreidx(mutable v: &Value) -> boolean {
    let v_3 = v.args[3]
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let ptr = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        let val = v_2
        let mem = v_3
        if not is32_bit(c) {
            break
        }
        v.reset(OP_ARM64_FMOV_SSTORE)
        v.aux_int = int32_to_aux_int(c as int32)
        v.add_arg3(ptr, val, mem)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let idx = v_1
        let val = v_2
        let mem = v_3
        if not is32_bit(c) {
            break
        }
        v.reset(OP_ARM64_FMOV_SSTORE)
        v.aux_int = int32_to_aux_int(c as int32)
        v.add_arg3(idx, val, mem)
        return true
    }
    loop {
        let ptr = v_0
        if v_1.op != OP_ARM64_SL_LCONST or aux_int_to_int64(v_1.aux_int) != 2 {
            break
        }
        let idx = v_1.args[0]
        let val = v_2
        let mem = v_3
        v.reset(OP_ARM64_FMOV_SSTOREIDX4)
        v.add_arg4(ptr, idx, val, mem)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_SL_LCONST or aux_int_to_int64(v_0.aux_int) != 2 {
            break
        }
        let idx = v_0.args[0]
        let ptr = v_1
        let val = v_2
        let mem = v_3
        v.reset(OP_ARM64_FMOV_SSTOREIDX4)
        v.add_arg4(ptr, idx, val, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_fmov_sstoreidx4 cmd/compile/internal/ssa.rewriteValueARM64_OpARM64FMOVSstoreidx4
function rewrite_value_arm64_op_arm64_fmov_sstoreidx4(mutable v: &Value) -> boolean {
    let v_3 = v.args[3]
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let ptr = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        let val = v_2
        let mem = v_3
        if not is32_bit(c << 2) {
            break
        }
        v.reset(OP_ARM64_FMOV_SSTORE)
        v.aux_int = int32_to_aux_int((c as int32) << 2)
        v.add_arg3(ptr, val, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_fmuld cmd/compile/internal/ssa.rewriteValueARM64_OpARM64FMULD
function rewrite_value_arm64_op_arm64_fmuld(mutable v: &Value) -> boolean {
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                if v_0.op != OP_ARM64_FNEGD {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let x = v_0.args[0]
                let y = v_1
                v.reset(OP_ARM64_FNMULD)
                v.add_arg2(x, y)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_fmuls cmd/compile/internal/ssa.rewriteValueARM64_OpARM64FMULS
function rewrite_value_arm64_op_arm64_fmuls(mutable v: &Value) -> boolean {
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                if v_0.op != OP_ARM64_FNEGS {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let x = v_0.args[0]
                let y = v_1
                v.reset(OP_ARM64_FNMULS)
                v.add_arg2(x, y)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_fnegd cmd/compile/internal/ssa.rewriteValueARM64_OpARM64FNEGD
function rewrite_value_arm64_op_arm64_fnegd(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP_ARM64_FMULD {
            break
        }
        let y = v_0.args[1]
        let x = v_0.args[0]
        v.reset(OP_ARM64_FNMULD)
        v.add_arg2(x, y)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_FNMULD {
            break
        }
        let y = v_0.args[1]
        let x = v_0.args[0]
        v.reset(OP_ARM64_FMULD)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_fnegs cmd/compile/internal/ssa.rewriteValueARM64_OpARM64FNEGS
function rewrite_value_arm64_op_arm64_fnegs(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP_ARM64_FMULS {
            break
        }
        let y = v_0.args[1]
        let x = v_0.args[0]
        v.reset(OP_ARM64_FNMULS)
        v.add_arg2(x, y)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_FNMULS {
            break
        }
        let y = v_0.args[1]
        let x = v_0.args[0]
        v.reset(OP_ARM64_FMULS)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_fnmuld cmd/compile/internal/ssa.rewriteValueARM64_OpARM64FNMULD
function rewrite_value_arm64_op_arm64_fnmuld(mutable v: &Value) -> boolean {
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                if v_0.op != OP_ARM64_FNEGD {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let x = v_0.args[0]
                let y = v_1
                v.reset(OP_ARM64_FMULD)
                v.add_arg2(x, y)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_fnmuls cmd/compile/internal/ssa.rewriteValueARM64_OpARM64FNMULS
function rewrite_value_arm64_op_arm64_fnmuls(mutable v: &Value) -> boolean {
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                if v_0.op != OP_ARM64_FNEGS {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let x = v_0.args[0]
                let y = v_1
                v.reset(OP_ARM64_FMULS)
                v.add_arg2(x, y)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_fstpq cmd/compile/internal/ssa.rewriteValueARM64_OpARM64FSTPQ
function rewrite_value_arm64_op_arm64_fstpq(mutable v: &Value) -> boolean {
    let v_3 = v.args[3]
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let b = v.block
    let config = b.func.config
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_ARM64_AD_DCONST {
            break
        }
        let off2 = aux_int_to_int64(v_0.aux_int)
        let ptr = v_0.args[0]
        let val1 = v_1
        let val2 = v_2
        let mem = v_3
        if not (is32_bit((off1 as int64) + off2) and (ptr.op != OP_SB or not config.ctxt_field.flag_dynlink)) {
            break
        }
        v.reset(OP_ARM64_FSTPQ)
        v.aux_int = int32_to_aux_int(off1 + (off2 as int32))
        v.aux = sym_to_aux(sym)
        v.add_arg4(ptr, val1, val2, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP_ARM64_MOV_DADDR {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let ptr = v_0.args[0]
        let val1 = v_1
        let val2 = v_2
        let mem = v_3
        if not (can_merge_sym(sym1, sym2) and is32_bit((off1 as int64) + (off2 as int64)) and (ptr.op != OP_SB or not config.ctxt_field.flag_dynlink)) {
            break
        }
        v.reset(OP_ARM64_FSTPQ)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg4(ptr, val1, val2, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_fsubd cmd/compile/internal/ssa.rewriteValueARM64_OpARM64FSUBD
function rewrite_value_arm64_op_arm64_fsubd(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let mutable a = v_0
        if v_1.op != OP_ARM64_FMULD {
            break
        }
        let y = v_1.args[1]
        let x = v_1.args[0]
        if not a.block.func.use_fma(v) {
            break
        }
        v.reset(OP_ARM64_FMSUBD)
        v.add_arg3(a, x, y)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_FMULD {
            break
        }
        let y = v_0.args[1]
        let x = v_0.args[0]
        let mutable a = v_1
        if not a.block.func.use_fma(v) {
            break
        }
        v.reset(OP_ARM64_FNMSUBD)
        v.add_arg3(a, x, y)
        return true
    }
    loop {
        let mutable a = v_0
        if v_1.op != OP_ARM64_FNMULD {
            break
        }
        let y = v_1.args[1]
        let x = v_1.args[0]
        if not a.block.func.use_fma(v) {
            break
        }
        v.reset(OP_ARM64_FMADDD)
        v.add_arg3(a, x, y)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_FNMULD {
            break
        }
        let y = v_0.args[1]
        let x = v_0.args[0]
        let mutable a = v_1
        if not a.block.func.use_fma(v) {
            break
        }
        v.reset(OP_ARM64_FNMADDD)
        v.add_arg3(a, x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_fsubs cmd/compile/internal/ssa.rewriteValueARM64_OpARM64FSUBS
function rewrite_value_arm64_op_arm64_fsubs(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let mutable a = v_0
        if v_1.op != OP_ARM64_FMULS {
            break
        }
        let y = v_1.args[1]
        let x = v_1.args[0]
        if not a.block.func.use_fma(v) {
            break
        }
        v.reset(OP_ARM64_FMSUBS)
        v.add_arg3(a, x, y)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_FMULS {
            break
        }
        let y = v_0.args[1]
        let x = v_0.args[0]
        let mutable a = v_1
        if not a.block.func.use_fma(v) {
            break
        }
        v.reset(OP_ARM64_FNMSUBS)
        v.add_arg3(a, x, y)
        return true
    }
    loop {
        let mutable a = v_0
        if v_1.op != OP_ARM64_FNMULS {
            break
        }
        let y = v_1.args[1]
        let x = v_1.args[0]
        if not a.block.func.use_fma(v) {
            break
        }
        v.reset(OP_ARM64_FMADDS)
        v.add_arg3(a, x, y)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_FNMULS {
            break
        }
        let y = v_0.args[1]
        let x = v_0.args[0]
        let mutable a = v_1
        if not a.block.func.use_fma(v) {
            break
        }
        v.reset(OP_ARM64_FNMADDS)
        v.add_arg3(a, x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_greater_equal cmd/compile/internal/ssa.rewriteValueARM64_OpARM64GreaterEqual
function rewrite_value_arm64_op_arm64_greater_equal(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        if v_0.op != OP_ARM64_CM_PCONST or aux_int_to_int64(v_0.aux_int) != 0 {
            break
        }
        let z = v_0.args[0]
        if z.op != OP_ARM64_AND {
            break
        }
        let y = z.args[1]
        let x = z.args[0]
        if not (z.uses == 1) {
            break
        }
        v.reset(OP_ARM64_GREATER_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_TST, types::type_flags)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_CMP_WCONST or aux_int_to_int32(v_0.aux_int) != 0 {
            break
        }
        let x = v_0.args[0]
        if x.op != OP_ARM64_AN_DCONST {
            break
        }
        let c = aux_int_to_int64(x.aux_int)
        let y = x.args[0]
        if not (x.uses == 1) {
            break
        }
        v.reset(OP_ARM64_GREATER_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_TST_WCONST, types::type_flags)
        v0.aux_int = int32_to_aux_int(c as int32)
        v0.add_arg(y)
        v.add_arg(v0)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_CMP_WCONST or aux_int_to_int32(v_0.aux_int) != 0 {
            break
        }
        let z = v_0.args[0]
        if z.op != OP_ARM64_AND {
            break
        }
        let y = z.args[1]
        let x = z.args[0]
        if not (z.uses == 1) {
            break
        }
        v.reset(OP_ARM64_GREATER_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_TSTW, types::type_flags)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_CM_PCONST or aux_int_to_int64(v_0.aux_int) != 0 {
            break
        }
        let x = v_0.args[0]
        if x.op != OP_ARM64_AN_DCONST {
            break
        }
        let c = aux_int_to_int64(x.aux_int)
        let y = x.args[0]
        if not (x.uses == 1) {
            break
        }
        v.reset(OP_ARM64_GREATER_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_TS_TCONST, types::type_flags)
        v0.aux_int = int64_to_aux_int(c)
        v0.add_arg(y)
        v.add_arg(v0)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_CM_PCONST or aux_int_to_int64(v_0.aux_int) != 0 {
            break
        }
        let x = v_0.args[0]
        if x.op != OP_ARM64_AD_DCONST {
            break
        }
        let c = aux_int_to_int64(x.aux_int)
        let y = x.args[0]
        if not (x.uses == 1) {
            break
        }
        v.reset(OP_ARM64_GREATER_EQUAL_NOOV)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_CM_NCONST, types::type_flags)
        v0.aux_int = int64_to_aux_int(c)
        v0.add_arg(y)
        v.add_arg(v0)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_CMP_WCONST or aux_int_to_int32(v_0.aux_int) != 0 {
            break
        }
        let x = v_0.args[0]
        if x.op != OP_ARM64_AD_DCONST {
            break
        }
        let c = aux_int_to_int64(x.aux_int)
        let y = x.args[0]
        if not (x.uses == 1) {
            break
        }
        v.reset(OP_ARM64_GREATER_EQUAL_NOOV)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_CMN_WCONST, types::type_flags)
        v0.aux_int = int32_to_aux_int(c as int32)
        v0.add_arg(y)
        v.add_arg(v0)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_CM_PCONST or aux_int_to_int64(v_0.aux_int) != 0 {
            break
        }
        let z = v_0.args[0]
        if z.op != OP_ARM64_ADD {
            break
        }
        let y = z.args[1]
        let x = z.args[0]
        if not (z.uses == 1) {
            break
        }
        v.reset(OP_ARM64_GREATER_EQUAL_NOOV)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_CMN, types::type_flags)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_CMP_WCONST or aux_int_to_int32(v_0.aux_int) != 0 {
            break
        }
        let z = v_0.args[0]
        if z.op != OP_ARM64_ADD {
            break
        }
        let y = z.args[1]
        let x = z.args[0]
        if not (z.uses == 1) {
            break
        }
        v.reset(OP_ARM64_GREATER_EQUAL_NOOV)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_CMNW, types::type_flags)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_CM_PCONST or aux_int_to_int64(v_0.aux_int) != 0 {
            break
        }
        let z = v_0.args[0]
        if z.op != OP_ARM64_MADD {
            break
        }
        let y = z.args[2]
        let a = z.args[0]
        let x = z.args[1]
        if not (z.uses == 1) {
            break
        }
        v.reset(OP_ARM64_GREATER_EQUAL_NOOV)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_CMN, types::type_flags)
        let mutable v1 = b.new_value0(v.pos, OP_ARM64_MUL, x.type)
        v1.add_arg2(x, y)
        v0.add_arg2(a, v1)
        v.add_arg(v0)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_CM_PCONST or aux_int_to_int64(v_0.aux_int) != 0 {
            break
        }
        let z = v_0.args[0]
        if z.op != OP_ARM64_MSUB {
            break
        }
        let y = z.args[2]
        let a = z.args[0]
        let x = z.args[1]
        if not (z.uses == 1) {
            break
        }
        v.reset(OP_ARM64_GREATER_EQUAL_NOOV)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_CMP, types::type_flags)
        let mutable v1 = b.new_value0(v.pos, OP_ARM64_MUL, x.type)
        v1.add_arg2(x, y)
        v0.add_arg2(a, v1)
        v.add_arg(v0)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_CMP_WCONST or aux_int_to_int32(v_0.aux_int) != 0 {
            break
        }
        let z = v_0.args[0]
        if z.op != OP_ARM64_MADDW {
            break
        }
        let y = z.args[2]
        let a = z.args[0]
        let x = z.args[1]
        if not (z.uses == 1) {
            break
        }
        v.reset(OP_ARM64_GREATER_EQUAL_NOOV)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_CMNW, types::type_flags)
        let mutable v1 = b.new_value0(v.pos, OP_ARM64_MULW, x.type)
        v1.add_arg2(x, y)
        v0.add_arg2(a, v1)
        v.add_arg(v0)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_CMP_WCONST or aux_int_to_int32(v_0.aux_int) != 0 {
            break
        }
        let z = v_0.args[0]
        if z.op != OP_ARM64_MSUBW {
            break
        }
        let y = z.args[2]
        let a = z.args[0]
        let x = z.args[1]
        if not (z.uses == 1) {
            break
        }
        v.reset(OP_ARM64_GREATER_EQUAL_NOOV)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_CMPW, types::type_flags)
        let mutable v1 = b.new_value0(v.pos, OP_ARM64_MULW, x.type)
        v1.add_arg2(x, y)
        v0.add_arg2(a, v1)
        v.add_arg(v0)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_FLAG_CONSTANT {
            break
        }
        let fc = aux_int_to_flag_constant(v_0.aux_int)
        v.reset(OP_ARM64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(b2i(fc.ge()))
        return true
    }
    loop {
        if v_0.op != OP_ARM64_INVERT_FLAGS {
            break
        }
        let x = v_0.args[0]
        v.reset(OP_ARM64_LESS_EQUAL)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_greater_equal_f cmd/compile/internal/ssa.rewriteValueARM64_OpARM64GreaterEqualF
function rewrite_value_arm64_op_arm64_greater_equal_f(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP_ARM64_INVERT_FLAGS {
            break
        }
        let x = v_0.args[0]
        v.reset(OP_ARM64_LESS_EQUAL_F)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_greater_equal_noov cmd/compile/internal/ssa.rewriteValueARM64_OpARM64GreaterEqualNoov
function rewrite_value_arm64_op_arm64_greater_equal_noov(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        if v_0.op != OP_ARM64_FLAG_CONSTANT {
            break
        }
        let fc = aux_int_to_flag_constant(v_0.aux_int)
        v.reset(OP_ARM64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(b2i(fc.ge_noov()))
        return true
    }
    loop {
        if v_0.op != OP_ARM64_INVERT_FLAGS {
            break
        }
        let x = v_0.args[0]
        v.reset(OP_ARM64_CSINC)
        v.aux_int = op_to_aux_int(OP_ARM64_NOT_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_LESS_THAN_NOOV, typ.bool)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_ARM64_MOV_DCONST, typ.u_int64)
        v1.aux_int = int64_to_aux_int(0)
        v.add_arg3(v0, v1, x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_greater_equal_u cmd/compile/internal/ssa.rewriteValueARM64_OpARM64GreaterEqualU
function rewrite_value_arm64_op_arm64_greater_equal_u(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP_ARM64_FLAG_CONSTANT {
            break
        }
        let fc = aux_int_to_flag_constant(v_0.aux_int)
        v.reset(OP_ARM64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(b2i(fc.uge()))
        return true
    }
    loop {
        if v_0.op != OP_ARM64_INVERT_FLAGS {
            break
        }
        let x = v_0.args[0]
        v.reset(OP_ARM64_LESS_EQUAL_U)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_greater_than cmd/compile/internal/ssa.rewriteValueARM64_OpARM64GreaterThan
function rewrite_value_arm64_op_arm64_greater_than(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        if v_0.op != OP_ARM64_CM_PCONST or aux_int_to_int64(v_0.aux_int) != 0 {
            break
        }
        let z = v_0.args[0]
        if z.op != OP_ARM64_AND {
            break
        }
        let y = z.args[1]
        let x = z.args[0]
        if not (z.uses == 1) {
            break
        }
        v.reset(OP_ARM64_GREATER_THAN)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_TST, types::type_flags)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_CMP_WCONST or aux_int_to_int32(v_0.aux_int) != 0 {
            break
        }
        let x = v_0.args[0]
        if x.op != OP_ARM64_AN_DCONST {
            break
        }
        let c = aux_int_to_int64(x.aux_int)
        let y = x.args[0]
        if not (x.uses == 1) {
            break
        }
        v.reset(OP_ARM64_GREATER_THAN)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_TST_WCONST, types::type_flags)
        v0.aux_int = int32_to_aux_int(c as int32)
        v0.add_arg(y)
        v.add_arg(v0)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_CMP_WCONST or aux_int_to_int32(v_0.aux_int) != 0 {
            break
        }
        let z = v_0.args[0]
        if z.op != OP_ARM64_AND {
            break
        }
        let y = z.args[1]
        let x = z.args[0]
        if not (z.uses == 1) {
            break
        }
        v.reset(OP_ARM64_GREATER_THAN)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_TSTW, types::type_flags)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_CM_PCONST or aux_int_to_int64(v_0.aux_int) != 0 {
            break
        }
        let x = v_0.args[0]
        if x.op != OP_ARM64_AN_DCONST {
            break
        }
        let c = aux_int_to_int64(x.aux_int)
        let y = x.args[0]
        if not (x.uses == 1) {
            break
        }
        v.reset(OP_ARM64_GREATER_THAN)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_TS_TCONST, types::type_flags)
        v0.aux_int = int64_to_aux_int(c)
        v0.add_arg(y)
        v.add_arg(v0)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_FLAG_CONSTANT {
            break
        }
        let fc = aux_int_to_flag_constant(v_0.aux_int)
        v.reset(OP_ARM64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(b2i(fc.gt()))
        return true
    }
    loop {
        if v_0.op != OP_ARM64_INVERT_FLAGS {
            break
        }
        let x = v_0.args[0]
        v.reset(OP_ARM64_LESS_THAN)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_greater_than_f cmd/compile/internal/ssa.rewriteValueARM64_OpARM64GreaterThanF
function rewrite_value_arm64_op_arm64_greater_than_f(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP_ARM64_INVERT_FLAGS {
            break
        }
        let x = v_0.args[0]
        v.reset(OP_ARM64_LESS_THAN_F)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_greater_than_u cmd/compile/internal/ssa.rewriteValueARM64_OpARM64GreaterThanU
function rewrite_value_arm64_op_arm64_greater_than_u(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP_ARM64_FLAG_CONSTANT {
            break
        }
        let fc = aux_int_to_flag_constant(v_0.aux_int)
        v.reset(OP_ARM64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(b2i(fc.ugt()))
        return true
    }
    loop {
        if v_0.op != OP_ARM64_INVERT_FLAGS {
            break
        }
        let x = v_0.args[0]
        v.reset(OP_ARM64_LESS_THAN_U)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_ldp cmd/compile/internal/ssa.rewriteValueARM64_OpARM64LDP
function rewrite_value_arm64_op_arm64_ldp(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let b = v.block
    let config = b.func.config
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_ARM64_AD_DCONST {
            break
        }
        let off2 = aux_int_to_int64(v_0.aux_int)
        let ptr = v_0.args[0]
        let mem = v_1
        if not (is32_bit((off1 as int64) + off2) and (ptr.op != OP_SB or not config.ctxt_field.flag_dynlink)) {
            break
        }
        v.reset(OP_ARM64_LDP)
        v.aux_int = int32_to_aux_int(off1 + (off2 as int32))
        v.aux = sym_to_aux(sym)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP_ARM64_MOV_DADDR {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let ptr = v_0.args[0]
        let mem = v_1
        if not (can_merge_sym(sym1, sym2) and is32_bit((off1 as int64) + (off2 as int64)) and (ptr.op != OP_SB or not config.ctxt_field.flag_dynlink)) {
            break
        }
        v.reset(OP_ARM64_LDP)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg2(ptr, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_less_equal cmd/compile/internal/ssa.rewriteValueARM64_OpARM64LessEqual
function rewrite_value_arm64_op_arm64_less_equal(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        if v_0.op != OP_ARM64_CM_PCONST or aux_int_to_int64(v_0.aux_int) != 0 {
            break
        }
        let z = v_0.args[0]
        if z.op != OP_ARM64_AND {
            break
        }
        let y = z.args[1]
        let x = z.args[0]
        if not (z.uses == 1) {
            break
        }
        v.reset(OP_ARM64_LESS_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_TST, types::type_flags)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_CMP_WCONST or aux_int_to_int32(v_0.aux_int) != 0 {
            break
        }
        let x = v_0.args[0]
        if x.op != OP_ARM64_AN_DCONST {
            break
        }
        let c = aux_int_to_int64(x.aux_int)
        let y = x.args[0]
        if not (x.uses == 1) {
            break
        }
        v.reset(OP_ARM64_LESS_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_TST_WCONST, types::type_flags)
        v0.aux_int = int32_to_aux_int(c as int32)
        v0.add_arg(y)
        v.add_arg(v0)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_CMP_WCONST or aux_int_to_int32(v_0.aux_int) != 0 {
            break
        }
        let z = v_0.args[0]
        if z.op != OP_ARM64_AND {
            break
        }
        let y = z.args[1]
        let x = z.args[0]
        if not (z.uses == 1) {
            break
        }
        v.reset(OP_ARM64_LESS_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_TSTW, types::type_flags)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_CM_PCONST or aux_int_to_int64(v_0.aux_int) != 0 {
            break
        }
        let x = v_0.args[0]
        if x.op != OP_ARM64_AN_DCONST {
            break
        }
        let c = aux_int_to_int64(x.aux_int)
        let y = x.args[0]
        if not (x.uses == 1) {
            break
        }
        v.reset(OP_ARM64_LESS_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_TS_TCONST, types::type_flags)
        v0.aux_int = int64_to_aux_int(c)
        v0.add_arg(y)
        v.add_arg(v0)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_FLAG_CONSTANT {
            break
        }
        let fc = aux_int_to_flag_constant(v_0.aux_int)
        v.reset(OP_ARM64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(b2i(fc.le()))
        return true
    }
    loop {
        if v_0.op != OP_ARM64_INVERT_FLAGS {
            break
        }
        let x = v_0.args[0]
        v.reset(OP_ARM64_GREATER_EQUAL)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_less_equal_f cmd/compile/internal/ssa.rewriteValueARM64_OpARM64LessEqualF
function rewrite_value_arm64_op_arm64_less_equal_f(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP_ARM64_INVERT_FLAGS {
            break
        }
        let x = v_0.args[0]
        v.reset(OP_ARM64_GREATER_EQUAL_F)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_less_equal_u cmd/compile/internal/ssa.rewriteValueARM64_OpARM64LessEqualU
function rewrite_value_arm64_op_arm64_less_equal_u(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP_ARM64_FLAG_CONSTANT {
            break
        }
        let fc = aux_int_to_flag_constant(v_0.aux_int)
        v.reset(OP_ARM64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(b2i(fc.ule()))
        return true
    }
    loop {
        if v_0.op != OP_ARM64_INVERT_FLAGS {
            break
        }
        let x = v_0.args[0]
        v.reset(OP_ARM64_GREATER_EQUAL_U)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_less_than cmd/compile/internal/ssa.rewriteValueARM64_OpARM64LessThan
function rewrite_value_arm64_op_arm64_less_than(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        if v_0.op != OP_ARM64_CM_PCONST or aux_int_to_int64(v_0.aux_int) != 0 {
            break
        }
        let z = v_0.args[0]
        if z.op != OP_ARM64_AND {
            break
        }
        let y = z.args[1]
        let x = z.args[0]
        if not (z.uses == 1) {
            break
        }
        v.reset(OP_ARM64_LESS_THAN)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_TST, types::type_flags)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_CMP_WCONST or aux_int_to_int32(v_0.aux_int) != 0 {
            break
        }
        let x = v_0.args[0]
        if x.op != OP_ARM64_AN_DCONST {
            break
        }
        let c = aux_int_to_int64(x.aux_int)
        let y = x.args[0]
        if not (x.uses == 1) {
            break
        }
        v.reset(OP_ARM64_LESS_THAN)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_TST_WCONST, types::type_flags)
        v0.aux_int = int32_to_aux_int(c as int32)
        v0.add_arg(y)
        v.add_arg(v0)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_CMP_WCONST or aux_int_to_int32(v_0.aux_int) != 0 {
            break
        }
        let z = v_0.args[0]
        if z.op != OP_ARM64_AND {
            break
        }
        let y = z.args[1]
        let x = z.args[0]
        if not (z.uses == 1) {
            break
        }
        v.reset(OP_ARM64_LESS_THAN)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_TSTW, types::type_flags)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_CM_PCONST or aux_int_to_int64(v_0.aux_int) != 0 {
            break
        }
        let x = v_0.args[0]
        if x.op != OP_ARM64_AN_DCONST {
            break
        }
        let c = aux_int_to_int64(x.aux_int)
        let y = x.args[0]
        if not (x.uses == 1) {
            break
        }
        v.reset(OP_ARM64_LESS_THAN)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_TS_TCONST, types::type_flags)
        v0.aux_int = int64_to_aux_int(c)
        v0.add_arg(y)
        v.add_arg(v0)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_CM_PCONST or aux_int_to_int64(v_0.aux_int) != 0 {
            break
        }
        let x = v_0.args[0]
        if x.op != OP_ARM64_AD_DCONST {
            break
        }
        let c = aux_int_to_int64(x.aux_int)
        let y = x.args[0]
        if not (x.uses == 1) {
            break
        }
        v.reset(OP_ARM64_LESS_THAN_NOOV)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_CM_NCONST, types::type_flags)
        v0.aux_int = int64_to_aux_int(c)
        v0.add_arg(y)
        v.add_arg(v0)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_CMP_WCONST or aux_int_to_int32(v_0.aux_int) != 0 {
            break
        }
        let x = v_0.args[0]
        if x.op != OP_ARM64_AD_DCONST {
            break
        }
        let c = aux_int_to_int64(x.aux_int)
        let y = x.args[0]
        if not (x.uses == 1) {
            break
        }
        v.reset(OP_ARM64_LESS_THAN_NOOV)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_CMN_WCONST, types::type_flags)
        v0.aux_int = int32_to_aux_int(c as int32)
        v0.add_arg(y)
        v.add_arg(v0)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_CM_PCONST or aux_int_to_int64(v_0.aux_int) != 0 {
            break
        }
        let z = v_0.args[0]
        if z.op != OP_ARM64_ADD {
            break
        }
        let y = z.args[1]
        let x = z.args[0]
        if not (z.uses == 1) {
            break
        }
        v.reset(OP_ARM64_LESS_THAN_NOOV)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_CMN, types::type_flags)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_CMP_WCONST or aux_int_to_int32(v_0.aux_int) != 0 {
            break
        }
        let z = v_0.args[0]
        if z.op != OP_ARM64_ADD {
            break
        }
        let y = z.args[1]
        let x = z.args[0]
        if not (z.uses == 1) {
            break
        }
        v.reset(OP_ARM64_LESS_THAN_NOOV)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_CMNW, types::type_flags)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_CM_PCONST or aux_int_to_int64(v_0.aux_int) != 0 {
            break
        }
        let z = v_0.args[0]
        if z.op != OP_ARM64_MADD {
            break
        }
        let y = z.args[2]
        let a = z.args[0]
        let x = z.args[1]
        if not (z.uses == 1) {
            break
        }
        v.reset(OP_ARM64_LESS_THAN_NOOV)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_CMN, types::type_flags)
        let mutable v1 = b.new_value0(v.pos, OP_ARM64_MUL, x.type)
        v1.add_arg2(x, y)
        v0.add_arg2(a, v1)
        v.add_arg(v0)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_CM_PCONST or aux_int_to_int64(v_0.aux_int) != 0 {
            break
        }
        let z = v_0.args[0]
        if z.op != OP_ARM64_MSUB {
            break
        }
        let y = z.args[2]
        let a = z.args[0]
        let x = z.args[1]
        if not (z.uses == 1) {
            break
        }
        v.reset(OP_ARM64_LESS_THAN_NOOV)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_CMP, types::type_flags)
        let mutable v1 = b.new_value0(v.pos, OP_ARM64_MUL, x.type)
        v1.add_arg2(x, y)
        v0.add_arg2(a, v1)
        v.add_arg(v0)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_CMP_WCONST or aux_int_to_int32(v_0.aux_int) != 0 {
            break
        }
        let z = v_0.args[0]
        if z.op != OP_ARM64_MADDW {
            break
        }
        let y = z.args[2]
        let a = z.args[0]
        let x = z.args[1]
        if not (z.uses == 1) {
            break
        }
        v.reset(OP_ARM64_LESS_THAN_NOOV)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_CMNW, types::type_flags)
        let mutable v1 = b.new_value0(v.pos, OP_ARM64_MULW, x.type)
        v1.add_arg2(x, y)
        v0.add_arg2(a, v1)
        v.add_arg(v0)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_CMP_WCONST or aux_int_to_int32(v_0.aux_int) != 0 {
            break
        }
        let z = v_0.args[0]
        if z.op != OP_ARM64_MSUBW {
            break
        }
        let y = z.args[2]
        let a = z.args[0]
        let x = z.args[1]
        if not (z.uses == 1) {
            break
        }
        v.reset(OP_ARM64_LESS_THAN_NOOV)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_CMPW, types::type_flags)
        let mutable v1 = b.new_value0(v.pos, OP_ARM64_MULW, x.type)
        v1.add_arg2(x, y)
        v0.add_arg2(a, v1)
        v.add_arg(v0)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_FLAG_CONSTANT {
            break
        }
        let fc = aux_int_to_flag_constant(v_0.aux_int)
        v.reset(OP_ARM64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(b2i(fc.lt()))
        return true
    }
    loop {
        if v_0.op != OP_ARM64_INVERT_FLAGS {
            break
        }
        let x = v_0.args[0]
        v.reset(OP_ARM64_GREATER_THAN)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_less_than_f cmd/compile/internal/ssa.rewriteValueARM64_OpARM64LessThanF
function rewrite_value_arm64_op_arm64_less_than_f(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP_ARM64_INVERT_FLAGS {
            break
        }
        let x = v_0.args[0]
        v.reset(OP_ARM64_GREATER_THAN_F)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_less_than_noov cmd/compile/internal/ssa.rewriteValueARM64_OpARM64LessThanNoov
function rewrite_value_arm64_op_arm64_less_than_noov(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        if v_0.op != OP_ARM64_FLAG_CONSTANT {
            break
        }
        let fc = aux_int_to_flag_constant(v_0.aux_int)
        v.reset(OP_ARM64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(b2i(fc.lt_noov()))
        return true
    }
    loop {
        if v_0.op != OP_ARM64_INVERT_FLAGS {
            break
        }
        let x = v_0.args[0]
        v.reset(OP_ARM64_CSEL0)
        v.aux_int = op_to_aux_int(OP_ARM64_NOT_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_GREATER_EQUAL_NOOV, typ.bool)
        v0.add_arg(x)
        v.add_arg2(v0, x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_less_than_u cmd/compile/internal/ssa.rewriteValueARM64_OpARM64LessThanU
function rewrite_value_arm64_op_arm64_less_than_u(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP_ARM64_FLAG_CONSTANT {
            break
        }
        let fc = aux_int_to_flag_constant(v_0.aux_int)
        v.reset(OP_ARM64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(b2i(fc.ult()))
        return true
    }
    loop {
        if v_0.op != OP_ARM64_INVERT_FLAGS {
            break
        }
        let x = v_0.args[0]
        v.reset(OP_ARM64_GREATER_THAN_U)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_lowered_panic_bounds_cr cmd/compile/internal/ssa.rewriteValueARM64_OpARM64LoweredPanicBoundsCR
function rewrite_value_arm64_op_arm64_lowered_panic_bounds_cr(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let kind = aux_int_to_int64(v.aux_int)
        let p = aux_to_panic_bounds_c(v.aux)
        if v_0.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let mem = v_1
        v.reset(OP_ARM64_LOWERED_PANIC_BOUNDS_CC)
        v.aux_int = int64_to_aux_int(kind)
        v.aux = panic_bounds_cc_to_aux(PanicBoundsCC { cx: p.c, cy: c })
        v.add_arg(mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_lowered_panic_bounds_rc cmd/compile/internal/ssa.rewriteValueARM64_OpARM64LoweredPanicBoundsRC
function rewrite_value_arm64_op_arm64_lowered_panic_bounds_rc(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let kind = aux_int_to_int64(v.aux_int)
        let p = aux_to_panic_bounds_c(v.aux)
        if v_0.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let mem = v_1
        v.reset(OP_ARM64_LOWERED_PANIC_BOUNDS_CC)
        v.aux_int = int64_to_aux_int(kind)
        v.aux = panic_bounds_cc_to_aux(PanicBoundsCC { cx: c, cy: p.c })
        v.add_arg(mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_lowered_panic_bounds_rr cmd/compile/internal/ssa.rewriteValueARM64_OpARM64LoweredPanicBoundsRR
function rewrite_value_arm64_op_arm64_lowered_panic_bounds_rr(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let kind = aux_int_to_int64(v.aux_int)
        let x = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        let mem = v_2
        v.reset(OP_ARM64_LOWERED_PANIC_BOUNDS_RC)
        v.aux_int = int64_to_aux_int(kind)
        v.aux = panic_bounds_c_to_aux(PanicBoundsC { c: c })
        v.add_arg2(x, mem)
        return true
    }
    loop {
        let kind = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let y = v_1
        let mem = v_2
        v.reset(OP_ARM64_LOWERED_PANIC_BOUNDS_CR)
        v.aux_int = int64_to_aux_int(kind)
        v.aux = panic_bounds_c_to_aux(PanicBoundsC { c: c })
        v.add_arg2(y, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_madd cmd/compile/internal/ssa.rewriteValueARM64_OpARM64MADD
function rewrite_value_arm64_op_arm64_madd(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let a = v_0
        let x = v_1
        if v_2.op != OP_ARM64_MOV_DCONST or aux_int_to_int64(v_2.aux_int) != -1 {
            break
        }
        v.reset(OP_ARM64_SUB)
        v.add_arg2(a, x)
        return true
    }
    loop {
        let a = v_0
        if v_2.op != OP_ARM64_MOV_DCONST or aux_int_to_int64(v_2.aux_int) != 0 {
            break
        }
        v.copy_of(a)
        return true
    }
    loop {
        let a = v_0
        let x = v_1
        if v_2.op != OP_ARM64_MOV_DCONST or aux_int_to_int64(v_2.aux_int) != 1 {
            break
        }
        v.reset(OP_ARM64_ADD)
        v.add_arg2(a, x)
        return true
    }
    loop {
        let a = v_0
        let x = v_1
        if v_2.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_2.aux_int)
        if not is_power_of_two(c) {
            break
        }
        v.reset(OP_ARM64_AD_DSHIFT_LL)
        v.aux_int = int64_to_aux_int(log64(c))
        v.add_arg2(a, x)
        return true
    }
    loop {
        let a = v_0
        let x = v_1
        if v_2.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_2.aux_int)
        if not (is_power_of_two(c - 1) and c >= 3) {
            break
        }
        v.reset(OP_ARM64_ADD)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_AD_DSHIFT_LL, x.type)
        v0.aux_int = int64_to_aux_int(log64(c - 1))
        v0.add_arg2(x, x)
        v.add_arg2(a, v0)
        return true
    }
    loop {
        let a = v_0
        let x = v_1
        if v_2.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_2.aux_int)
        if not (is_power_of_two(c + 1) and c >= 7) {
            break
        }
        v.reset(OP_ARM64_SUB)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_SU_BSHIFT_LL, x.type)
        v0.aux_int = int64_to_aux_int(log64(c + 1))
        v0.add_arg2(x, x)
        v.add_arg2(a, v0)
        return true
    }
    loop {
        let a = v_0
        let x = v_1
        if v_2.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_2.aux_int)
        if not (c % 3 == 0 and is_power_of_two(c / 3)) {
            break
        }
        v.reset(OP_ARM64_SU_BSHIFT_LL)
        v.aux_int = int64_to_aux_int(log64(c / 3))
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_SU_BSHIFT_LL, x.type)
        v0.aux_int = int64_to_aux_int(2)
        v0.add_arg2(x, x)
        v.add_arg2(a, v0)
        return true
    }
    loop {
        let a = v_0
        let x = v_1
        if v_2.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_2.aux_int)
        if not (c % 5 == 0 and is_power_of_two(c / 5)) {
            break
        }
        v.reset(OP_ARM64_AD_DSHIFT_LL)
        v.aux_int = int64_to_aux_int(log64(c / 5))
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_AD_DSHIFT_LL, x.type)
        v0.aux_int = int64_to_aux_int(2)
        v0.add_arg2(x, x)
        v.add_arg2(a, v0)
        return true
    }
    loop {
        let a = v_0
        let x = v_1
        if v_2.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_2.aux_int)
        if not (c % 7 == 0 and is_power_of_two(c / 7)) {
            break
        }
        v.reset(OP_ARM64_SU_BSHIFT_LL)
        v.aux_int = int64_to_aux_int(log64(c / 7))
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_SU_BSHIFT_LL, x.type)
        v0.aux_int = int64_to_aux_int(3)
        v0.add_arg2(x, x)
        v.add_arg2(a, v0)
        return true
    }
    loop {
        let a = v_0
        let x = v_1
        if v_2.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_2.aux_int)
        if not (c % 9 == 0 and is_power_of_two(c / 9)) {
            break
        }
        v.reset(OP_ARM64_AD_DSHIFT_LL)
        v.aux_int = int64_to_aux_int(log64(c / 9))
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_AD_DSHIFT_LL, x.type)
        v0.aux_int = int64_to_aux_int(3)
        v0.add_arg2(x, x)
        v.add_arg2(a, v0)
        return true
    }
    loop {
        let a = v_0
        if v_1.op != OP_ARM64_MOV_DCONST or aux_int_to_int64(v_1.aux_int) != -1 {
            break
        }
        let x = v_2
        v.reset(OP_ARM64_SUB)
        v.add_arg2(a, x)
        return true
    }
    loop {
        let a = v_0
        if v_1.op != OP_ARM64_MOV_DCONST or aux_int_to_int64(v_1.aux_int) != 0 {
            break
        }
        v.copy_of(a)
        return true
    }
    loop {
        let a = v_0
        if v_1.op != OP_ARM64_MOV_DCONST or aux_int_to_int64(v_1.aux_int) != 1 {
            break
        }
        let x = v_2
        v.reset(OP_ARM64_ADD)
        v.add_arg2(a, x)
        return true
    }
    loop {
        let a = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        let x = v_2
        if not is_power_of_two(c) {
            break
        }
        v.reset(OP_ARM64_AD_DSHIFT_LL)
        v.aux_int = int64_to_aux_int(log64(c))
        v.add_arg2(a, x)
        return true
    }
    loop {
        let a = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        let x = v_2
        if not (is_power_of_two(c - 1) and c >= 3) {
            break
        }
        v.reset(OP_ARM64_ADD)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_AD_DSHIFT_LL, x.type)
        v0.aux_int = int64_to_aux_int(log64(c - 1))
        v0.add_arg2(x, x)
        v.add_arg2(a, v0)
        return true
    }
    loop {
        let a = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        let x = v_2
        if not (is_power_of_two(c + 1) and c >= 7) {
            break
        }
        v.reset(OP_ARM64_SUB)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_SU_BSHIFT_LL, x.type)
        v0.aux_int = int64_to_aux_int(log64(c + 1))
        v0.add_arg2(x, x)
        v.add_arg2(a, v0)
        return true
    }
    loop {
        let a = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        let x = v_2
        if not (c % 3 == 0 and is_power_of_two(c / 3)) {
            break
        }
        v.reset(OP_ARM64_SU_BSHIFT_LL)
        v.aux_int = int64_to_aux_int(log64(c / 3))
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_SU_BSHIFT_LL, x.type)
        v0.aux_int = int64_to_aux_int(2)
        v0.add_arg2(x, x)
        v.add_arg2(a, v0)
        return true
    }
    loop {
        let a = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        let x = v_2
        if not (c % 5 == 0 and is_power_of_two(c / 5)) {
            break
        }
        v.reset(OP_ARM64_AD_DSHIFT_LL)
        v.aux_int = int64_to_aux_int(log64(c / 5))
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_AD_DSHIFT_LL, x.type)
        v0.aux_int = int64_to_aux_int(2)
        v0.add_arg2(x, x)
        v.add_arg2(a, v0)
        return true
    }
    loop {
        let a = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        let x = v_2
        if not (c % 7 == 0 and is_power_of_two(c / 7)) {
            break
        }
        v.reset(OP_ARM64_SU_BSHIFT_LL)
        v.aux_int = int64_to_aux_int(log64(c / 7))
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_SU_BSHIFT_LL, x.type)
        v0.aux_int = int64_to_aux_int(3)
        v0.add_arg2(x, x)
        v.add_arg2(a, v0)
        return true
    }
    loop {
        let a = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        let x = v_2
        if not (c % 9 == 0 and is_power_of_two(c / 9)) {
            break
        }
        v.reset(OP_ARM64_AD_DSHIFT_LL)
        v.aux_int = int64_to_aux_int(log64(c / 9))
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_AD_DSHIFT_LL, x.type)
        v0.aux_int = int64_to_aux_int(3)
        v0.add_arg2(x, x)
        v.add_arg2(a, v0)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let x = v_1
        let y = v_2
        v.reset(OP_ARM64_AD_DCONST)
        v.aux_int = int64_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_MUL, x.type)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
    loop {
        let a = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        if v_2.op != OP_ARM64_MOV_DCONST {
            break
        }
        let d = aux_int_to_int64(v_2.aux_int)
        v.reset(OP_ARM64_AD_DCONST)
        v.aux_int = int64_to_aux_int(c * d)
        v.add_arg(a)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_maddw cmd/compile/internal/ssa.rewriteValueARM64_OpARM64MADDW
function rewrite_value_arm64_op_arm64_maddw(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let a = v_0
        let x = v_1
        if v_2.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_2.aux_int)
        if not (c as int32 == -1) {
            break
        }
        v.reset(OP_ARM64_MOVW_UREG)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_SUB, a.type)
        v0.add_arg2(a, x)
        v.add_arg(v0)
        return true
    }
    loop {
        let a = v_0
        if v_2.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_2.aux_int)
        if not (c as int32 == 0) {
            break
        }
        v.reset(OP_ARM64_MOVW_UREG)
        v.add_arg(a)
        return true
    }
    loop {
        let a = v_0
        let x = v_1
        if v_2.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_2.aux_int)
        if not (c as int32 == 1) {
            break
        }
        v.reset(OP_ARM64_MOVW_UREG)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_ADD, a.type)
        v0.add_arg2(a, x)
        v.add_arg(v0)
        return true
    }
    loop {
        let a = v_0
        let x = v_1
        if v_2.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_2.aux_int)
        if not is_power_of_two(c) {
            break
        }
        v.reset(OP_ARM64_MOVW_UREG)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_AD_DSHIFT_LL, a.type)
        v0.aux_int = int64_to_aux_int(log64(c))
        v0.add_arg2(a, x)
        v.add_arg(v0)
        return true
    }
    loop {
        let a = v_0
        let x = v_1
        if v_2.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_2.aux_int)
        if not (is_power_of_two(c - 1) and c as int32 >= 3) {
            break
        }
        v.reset(OP_ARM64_MOVW_UREG)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_ADD, a.type)
        let mutable v1 = b.new_value0(v.pos, OP_ARM64_AD_DSHIFT_LL, x.type)
        v1.aux_int = int64_to_aux_int(log64(c - 1))
        v1.add_arg2(x, x)
        v0.add_arg2(a, v1)
        v.add_arg(v0)
        return true
    }
    loop {
        let a = v_0
        let x = v_1
        if v_2.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_2.aux_int)
        if not (is_power_of_two(c + 1) and c as int32 >= 7) {
            break
        }
        v.reset(OP_ARM64_MOVW_UREG)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_SUB, a.type)
        let mutable v1 = b.new_value0(v.pos, OP_ARM64_SU_BSHIFT_LL, x.type)
        v1.aux_int = int64_to_aux_int(log64(c + 1))
        v1.add_arg2(x, x)
        v0.add_arg2(a, v1)
        v.add_arg(v0)
        return true
    }
    loop {
        let a = v_0
        let x = v_1
        if v_2.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_2.aux_int)
        if not (c % 3 == 0 and is_power_of_two(c / 3) and is32_bit(c)) {
            break
        }
        v.reset(OP_ARM64_MOVW_UREG)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_SU_BSHIFT_LL, a.type)
        v0.aux_int = int64_to_aux_int(log64(c / 3))
        let mutable v1 = b.new_value0(v.pos, OP_ARM64_SU_BSHIFT_LL, x.type)
        v1.aux_int = int64_to_aux_int(2)
        v1.add_arg2(x, x)
        v0.add_arg2(a, v1)
        v.add_arg(v0)
        return true
    }
    loop {
        let a = v_0
        let x = v_1
        if v_2.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_2.aux_int)
        if not (c % 5 == 0 and is_power_of_two(c / 5) and is32_bit(c)) {
            break
        }
        v.reset(OP_ARM64_MOVW_UREG)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_AD_DSHIFT_LL, a.type)
        v0.aux_int = int64_to_aux_int(log64(c / 5))
        let mutable v1 = b.new_value0(v.pos, OP_ARM64_AD_DSHIFT_LL, x.type)
        v1.aux_int = int64_to_aux_int(2)
        v1.add_arg2(x, x)
        v0.add_arg2(a, v1)
        v.add_arg(v0)
        return true
    }
    loop {
        let a = v_0
        let x = v_1
        if v_2.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_2.aux_int)
        if not (c % 7 == 0 and is_power_of_two(c / 7) and is32_bit(c)) {
            break
        }
        v.reset(OP_ARM64_MOVW_UREG)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_SU_BSHIFT_LL, a.type)
        v0.aux_int = int64_to_aux_int(log64(c / 7))
        let mutable v1 = b.new_value0(v.pos, OP_ARM64_SU_BSHIFT_LL, x.type)
        v1.aux_int = int64_to_aux_int(3)
        v1.add_arg2(x, x)
        v0.add_arg2(a, v1)
        v.add_arg(v0)
        return true
    }
    loop {
        let a = v_0
        let x = v_1
        if v_2.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_2.aux_int)
        if not (c % 9 == 0 and is_power_of_two(c / 9) and is32_bit(c)) {
            break
        }
        v.reset(OP_ARM64_MOVW_UREG)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_AD_DSHIFT_LL, a.type)
        v0.aux_int = int64_to_aux_int(log64(c / 9))
        let mutable v1 = b.new_value0(v.pos, OP_ARM64_AD_DSHIFT_LL, x.type)
        v1.aux_int = int64_to_aux_int(3)
        v1.add_arg2(x, x)
        v0.add_arg2(a, v1)
        v.add_arg(v0)
        return true
    }
    loop {
        let a = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        let x = v_2
        if not (c as int32 == -1) {
            break
        }
        v.reset(OP_ARM64_MOVW_UREG)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_SUB, a.type)
        v0.add_arg2(a, x)
        v.add_arg(v0)
        return true
    }
    loop {
        let a = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        if not (c as int32 == 0) {
            break
        }
        v.reset(OP_ARM64_MOVW_UREG)
        v.add_arg(a)
        return true
    }
    loop {
        let a = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        let x = v_2
        if not (c as int32 == 1) {
            break
        }
        v.reset(OP_ARM64_MOVW_UREG)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_ADD, a.type)
        v0.add_arg2(a, x)
        v.add_arg(v0)
        return true
    }
    loop {
        let a = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        let x = v_2
        if not is_power_of_two(c) {
            break
        }
        v.reset(OP_ARM64_MOVW_UREG)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_AD_DSHIFT_LL, a.type)
        v0.aux_int = int64_to_aux_int(log64(c))
        v0.add_arg2(a, x)
        v.add_arg(v0)
        return true
    }
    loop {
        let a = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        let x = v_2
        if not (is_power_of_two(c - 1) and c as int32 >= 3) {
            break
        }
        v.reset(OP_ARM64_MOVW_UREG)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_ADD, a.type)
        let mutable v1 = b.new_value0(v.pos, OP_ARM64_AD_DSHIFT_LL, x.type)
        v1.aux_int = int64_to_aux_int(log64(c - 1))
        v1.add_arg2(x, x)
        v0.add_arg2(a, v1)
        v.add_arg(v0)
        return true
    }
    loop {
        let a = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        let x = v_2
        if not (is_power_of_two(c + 1) and c as int32 >= 7) {
            break
        }
        v.reset(OP_ARM64_MOVW_UREG)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_SUB, a.type)
        let mutable v1 = b.new_value0(v.pos, OP_ARM64_SU_BSHIFT_LL, x.type)
        v1.aux_int = int64_to_aux_int(log64(c + 1))
        v1.add_arg2(x, x)
        v0.add_arg2(a, v1)
        v.add_arg(v0)
        return true
    }
    loop {
        let a = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        let x = v_2
        if not (c % 3 == 0 and is_power_of_two(c / 3) and is32_bit(c)) {
            break
        }
        v.reset(OP_ARM64_MOVW_UREG)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_SU_BSHIFT_LL, a.type)
        v0.aux_int = int64_to_aux_int(log64(c / 3))
        let mutable v1 = b.new_value0(v.pos, OP_ARM64_SU_BSHIFT_LL, x.type)
        v1.aux_int = int64_to_aux_int(2)
        v1.add_arg2(x, x)
        v0.add_arg2(a, v1)
        v.add_arg(v0)
        return true
    }
    loop {
        let a = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        let x = v_2
        if not (c % 5 == 0 and is_power_of_two(c / 5) and is32_bit(c)) {
            break
        }
        v.reset(OP_ARM64_MOVW_UREG)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_AD_DSHIFT_LL, a.type)
        v0.aux_int = int64_to_aux_int(log64(c / 5))
        let mutable v1 = b.new_value0(v.pos, OP_ARM64_AD_DSHIFT_LL, x.type)
        v1.aux_int = int64_to_aux_int(2)
        v1.add_arg2(x, x)
        v0.add_arg2(a, v1)
        v.add_arg(v0)
        return true
    }
    loop {
        let a = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        let x = v_2
        if not (c % 7 == 0 and is_power_of_two(c / 7) and is32_bit(c)) {
            break
        }
        v.reset(OP_ARM64_MOVW_UREG)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_SU_BSHIFT_LL, a.type)
        v0.aux_int = int64_to_aux_int(log64(c / 7))
        let mutable v1 = b.new_value0(v.pos, OP_ARM64_SU_BSHIFT_LL, x.type)
        v1.aux_int = int64_to_aux_int(3)
        v1.add_arg2(x, x)
        v0.add_arg2(a, v1)
        v.add_arg(v0)
        return true
    }
    loop {
        let a = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        let x = v_2
        if not (c % 9 == 0 and is_power_of_two(c / 9) and is32_bit(c)) {
            break
        }
        v.reset(OP_ARM64_MOVW_UREG)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_AD_DSHIFT_LL, a.type)
        v0.aux_int = int64_to_aux_int(log64(c / 9))
        let mutable v1 = b.new_value0(v.pos, OP_ARM64_AD_DSHIFT_LL, x.type)
        v1.aux_int = int64_to_aux_int(3)
        v1.add_arg2(x, x)
        v0.add_arg2(a, v1)
        v.add_arg(v0)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let x = v_1
        let y = v_2
        v.reset(OP_ARM64_MOVW_UREG)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_AD_DCONST, x.type)
        v0.aux_int = int64_to_aux_int(c)
        let mutable v1 = b.new_value0(v.pos, OP_ARM64_MULW, x.type)
        v1.add_arg2(x, y)
        v0.add_arg(v1)
        v.add_arg(v0)
        return true
    }
    loop {
        let a = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        if v_2.op != OP_ARM64_MOV_DCONST {
            break
        }
        let d = aux_int_to_int64(v_2.aux_int)
        v.reset(OP_ARM64_MOVW_UREG)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_AD_DCONST, a.type)
        v0.aux_int = int64_to_aux_int(c * d)
        v0.add_arg(a)
        v.add_arg(v0)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_mneg cmd/compile/internal/ssa.rewriteValueARM64_OpARM64MNEG
function rewrite_value_arm64_op_arm64_mneg(mutable v: &Value) -> boolean {
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    let mutable b = v.block
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                if v_1.op != OP_ARM64_MOV_DCONST or aux_int_to_int64(v_1.aux_int) != -1 {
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
                if v_1.op != OP_ARM64_MOV_DCONST or aux_int_to_int64(v_1.aux_int) != 0 {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_ARM64_MOV_DCONST)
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
                if v_1.op != OP_ARM64_MOV_DCONST or aux_int_to_int64(v_1.aux_int) != 1 {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_ARM64_NEG)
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
                if v_1.op != OP_ARM64_MOV_DCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int64(v_1.aux_int)
                if not is_power_of_two(c) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_ARM64_NEG)
                let mutable v0 = b.new_value0(v.pos, OP_ARM64_SL_LCONST, x.type)
                v0.aux_int = int64_to_aux_int(log64(c))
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
                if v_1.op != OP_ARM64_MOV_DCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int64(v_1.aux_int)
                if not (is_power_of_two(c - 1) and c >= 3) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_ARM64_NEG)
                let mutable v0 = b.new_value0(v.pos, OP_ARM64_AD_DSHIFT_LL, x.type)
                v0.aux_int = int64_to_aux_int(log64(c - 1))
                v0.add_arg2(x, x)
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
                if v_1.op != OP_ARM64_MOV_DCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int64(v_1.aux_int)
                if not (is_power_of_two(c + 1) and c >= 7) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_ARM64_NEG)
                let mutable v0 = b.new_value0(v.pos, OP_ARM64_AD_DSHIFT_LL, x.type)
                v0.aux_int = int64_to_aux_int(log64(c + 1))
                let mutable v1 = b.new_value0(v.pos, OP_ARM64_NEG, x.type)
                v1.add_arg(x)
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
                let x = v_0
                if v_1.op != OP_ARM64_MOV_DCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int64(v_1.aux_int)
                if not (c % 3 == 0 and is_power_of_two(c / 3)) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_ARM64_SL_LCONST)
                v.type = x.type
                v.aux_int = int64_to_aux_int(log64(c / 3))
                let mutable v0 = b.new_value0(v.pos, OP_ARM64_SU_BSHIFT_LL, x.type)
                v0.aux_int = int64_to_aux_int(2)
                v0.add_arg2(x, x)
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
                if v_1.op != OP_ARM64_MOV_DCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int64(v_1.aux_int)
                if not (c % 5 == 0 and is_power_of_two(c / 5)) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_ARM64_NEG)
                let mutable v0 = b.new_value0(v.pos, OP_ARM64_SL_LCONST, x.type)
                v0.aux_int = int64_to_aux_int(log64(c / 5))
                let mutable v1 = b.new_value0(v.pos, OP_ARM64_AD_DSHIFT_LL, x.type)
                v1.aux_int = int64_to_aux_int(2)
                v1.add_arg2(x, x)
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
                if v_1.op != OP_ARM64_MOV_DCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int64(v_1.aux_int)
                if not (c % 7 == 0 and is_power_of_two(c / 7)) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_ARM64_SL_LCONST)
                v.type = x.type
                v.aux_int = int64_to_aux_int(log64(c / 7))
                let mutable v0 = b.new_value0(v.pos, OP_ARM64_SU_BSHIFT_LL, x.type)
                v0.aux_int = int64_to_aux_int(3)
                v0.add_arg2(x, x)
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
                if v_1.op != OP_ARM64_MOV_DCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int64(v_1.aux_int)
                if not (c % 9 == 0 and is_power_of_two(c / 9)) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_ARM64_NEG)
                let mutable v0 = b.new_value0(v.pos, OP_ARM64_SL_LCONST, x.type)
                v0.aux_int = int64_to_aux_int(log64(c / 9))
                let mutable v1 = b.new_value0(v.pos, OP_ARM64_AD_DSHIFT_LL, x.type)
                v1.aux_int = int64_to_aux_int(3)
                v1.add_arg2(x, x)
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
                if v_0.op != OP_ARM64_MOV_DCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int64(v_0.aux_int)
                if v_1.op != OP_ARM64_MOV_DCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let d = aux_int_to_int64(v_1.aux_int)
                v.reset(OP_ARM64_MOV_DCONST)
                v.aux_int = int64_to_aux_int(-c * d)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_mnegw cmd/compile/internal/ssa.rewriteValueARM64_OpARM64MNEGW
function rewrite_value_arm64_op_arm64_mnegw(mutable v: &Value) -> boolean {
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    let mutable b = v.block
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                if v_1.op != OP_ARM64_MOV_DCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int64(v_1.aux_int)
                if not (c as int32 == -1) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_ARM64_MOVW_UREG)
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
                if v_1.op != OP_ARM64_MOV_DCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int64(v_1.aux_int)
                if not (c as int32 == 0) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_ARM64_MOV_DCONST)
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
                if v_1.op != OP_ARM64_MOV_DCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int64(v_1.aux_int)
                if not (c as int32 == 1) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_ARM64_MOVW_UREG)
                let mutable v0 = b.new_value0(v.pos, OP_ARM64_NEG, x.type)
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
                if v_1.op != OP_ARM64_MOV_DCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int64(v_1.aux_int)
                if not is_power_of_two(c) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_ARM64_NEG)
                let mutable v0 = b.new_value0(v.pos, OP_ARM64_SL_LCONST, x.type)
                v0.aux_int = int64_to_aux_int(log64(c))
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
                if v_1.op != OP_ARM64_MOV_DCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int64(v_1.aux_int)
                if not (is_power_of_two(c - 1) and c as int32 >= 3) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_ARM64_MOVW_UREG)
                let mutable v0 = b.new_value0(v.pos, OP_ARM64_NEG, x.type)
                let mutable v1 = b.new_value0(v.pos, OP_ARM64_AD_DSHIFT_LL, x.type)
                v1.aux_int = int64_to_aux_int(log64(c - 1))
                v1.add_arg2(x, x)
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
                if v_1.op != OP_ARM64_MOV_DCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int64(v_1.aux_int)
                if not (is_power_of_two(c + 1) and c as int32 >= 7) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_ARM64_MOVW_UREG)
                let mutable v0 = b.new_value0(v.pos, OP_ARM64_NEG, x.type)
                let mutable v1 = b.new_value0(v.pos, OP_ARM64_AD_DSHIFT_LL, x.type)
                v1.aux_int = int64_to_aux_int(log64(c + 1))
                let mutable v2 = b.new_value0(v.pos, OP_ARM64_NEG, x.type)
                v2.add_arg(x)
                v1.add_arg2(v2, x)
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
                if v_1.op != OP_ARM64_MOV_DCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int64(v_1.aux_int)
                if not (c % 3 == 0 and is_power_of_two(c / 3) and is32_bit(c)) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_ARM64_MOVW_UREG)
                let mutable v0 = b.new_value0(v.pos, OP_ARM64_SL_LCONST, x.type)
                v0.aux_int = int64_to_aux_int(log64(c / 3))
                let mutable v1 = b.new_value0(v.pos, OP_ARM64_SU_BSHIFT_LL, x.type)
                v1.aux_int = int64_to_aux_int(2)
                v1.add_arg2(x, x)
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
                if v_1.op != OP_ARM64_MOV_DCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int64(v_1.aux_int)
                if not (c % 5 == 0 and is_power_of_two(c / 5) and is32_bit(c)) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_ARM64_MOVW_UREG)
                let mutable v0 = b.new_value0(v.pos, OP_ARM64_NEG, x.type)
                let mutable v1 = b.new_value0(v.pos, OP_ARM64_SL_LCONST, x.type)
                v1.aux_int = int64_to_aux_int(log64(c / 5))
                let mutable v2 = b.new_value0(v.pos, OP_ARM64_AD_DSHIFT_LL, x.type)
                v2.aux_int = int64_to_aux_int(2)
                v2.add_arg2(x, x)
                v1.add_arg(v2)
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
                if v_1.op != OP_ARM64_MOV_DCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int64(v_1.aux_int)
                if not (c % 7 == 0 and is_power_of_two(c / 7) and is32_bit(c)) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_ARM64_MOVW_UREG)
                let mutable v0 = b.new_value0(v.pos, OP_ARM64_SL_LCONST, x.type)
                v0.aux_int = int64_to_aux_int(log64(c / 7))
                let mutable v1 = b.new_value0(v.pos, OP_ARM64_SU_BSHIFT_LL, x.type)
                v1.aux_int = int64_to_aux_int(3)
                v1.add_arg2(x, x)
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
                if v_1.op != OP_ARM64_MOV_DCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int64(v_1.aux_int)
                if not (c % 9 == 0 and is_power_of_two(c / 9) and is32_bit(c)) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_ARM64_MOVW_UREG)
                let mutable v0 = b.new_value0(v.pos, OP_ARM64_NEG, x.type)
                let mutable v1 = b.new_value0(v.pos, OP_ARM64_SL_LCONST, x.type)
                v1.aux_int = int64_to_aux_int(log64(c / 9))
                let mutable v2 = b.new_value0(v.pos, OP_ARM64_AD_DSHIFT_LL, x.type)
                v2.aux_int = int64_to_aux_int(3)
                v2.add_arg2(x, x)
                v1.add_arg(v2)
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
                if v_0.op != OP_ARM64_MOV_DCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int64(v_0.aux_int)
                if v_1.op != OP_ARM64_MOV_DCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let d = aux_int_to_int64(v_1.aux_int)
                v.reset(OP_ARM64_MOV_DCONST)
                v.aux_int = int64_to_aux_int((-c * d) as uint32 as int64)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_mod cmd/compile/internal/ssa.rewriteValueARM64_OpARM64MOD
function rewrite_value_arm64_op_arm64_mod(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let d = aux_int_to_int64(v_1.aux_int)
        if not (d != 0) {
            break
        }
        v.reset(OP_ARM64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(c % d)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_modw cmd/compile/internal/ssa.rewriteValueARM64_OpARM64MODW
function rewrite_value_arm64_op_arm64_modw(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let d = aux_int_to_int64(v_1.aux_int)
        if not (d != 0) {
            break
        }
        v.reset(OP_ARM64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(((c as int32) % (d as int32)) as uint32 as int64)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_movb_uload cmd/compile/internal/ssa.rewriteValueARM64_OpARM64MOVBUload
function rewrite_value_arm64_op_arm64_movb_uload(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let b = v.block
    let config = b.func.config
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_ARM64_AD_DCONST {
            break
        }
        let off2 = aux_int_to_int64(v_0.aux_int)
        let ptr = v_0.args[0]
        let mem = v_1
        if not (is32_bit((off1 as int64) + off2) and (ptr.op != OP_SB or not config.ctxt_field.flag_dynlink)) {
            break
        }
        v.reset(OP_ARM64_MOVB_ULOAD)
        v.aux_int = int32_to_aux_int(off1 + (off2 as int32))
        v.aux = sym_to_aux(sym)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_ARM64_ADD {
            break
        }
        let idx = v_0.args[1]
        let ptr = v_0.args[0]
        let mem = v_1
        if not (off == 0 and sym == nil) {
            break
        }
        v.reset(OP_ARM64_MOVB_ULOADIDX)
        v.add_arg3(ptr, idx, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP_ARM64_MOV_DADDR {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let ptr = v_0.args[0]
        let mem = v_1
        if not (can_merge_sym(sym1, sym2) and is32_bit((off1 as int64) + (off2 as int64)) and (ptr.op != OP_SB or not config.ctxt_field.flag_dynlink)) {
            break
        }
        v.reset(OP_ARM64_MOVB_ULOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_SB or not sym_is_ro(sym) {
            break
        }
        v.reset(OP_ARM64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(read8(sym, off as int64) as int64)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_movb_uloadidx cmd/compile/internal/ssa.rewriteValueARM64_OpARM64MOVBUloadidx
function rewrite_value_arm64_op_arm64_movb_uloadidx(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let ptr = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        let mem = v_2
        if not is32_bit(c) {
            break
        }
        v.reset(OP_ARM64_MOVB_ULOAD)
        v.aux_int = int32_to_aux_int(c as int32)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let ptr = v_1
        let mem = v_2
        if not is32_bit(c) {
            break
        }
        v.reset(OP_ARM64_MOVB_ULOAD)
        v.aux_int = int32_to_aux_int(c as int32)
        v.add_arg2(ptr, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_movb_ureg cmd/compile/internal/ssa.rewriteValueARM64_OpARM64MOVBUreg
function rewrite_value_arm64_op_arm64_movb_ureg(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP_ARM64_AN_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let x = v_0.args[0]
        v.reset(OP_ARM64_AN_DCONST)
        v.aux_int = int64_to_aux_int(c & ((1 << 8) - 1))
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        v.reset(OP_ARM64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(c as uint8 as int64)
        return true
    }
    loop {
        let x = v_0
        if not (v.type.size() <= 1) {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_SL_LCONST {
            break
        }
        let lc = aux_int_to_int64(v_0.aux_int)
        if not (lc >= 8) {
            break
        }
        v.reset(OP_ARM64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(0)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_SL_LCONST {
            break
        }
        let lc = aux_int_to_int64(v_0.aux_int)
        let x = v_0.args[0]
        if not (lc < 8) {
            break
        }
        v.reset(OP_ARM64_UBFIZ)
        v.aux_int = arm64_bit_field_to_aux_int(arm_bf_aux_int(lc, 8 - lc))
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_SR_LCONST {
            break
        }
        let rc = aux_int_to_int64(v_0.aux_int)
        let x = v_0.args[0]
        if not (rc < 8) {
            break
        }
        v.reset(OP_ARM64_UBFX)
        v.aux_int = arm64_bit_field_to_aux_int(arm_bf_aux_int(rc, 8))
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_UBFX {
            break
        }
        let bfc = aux_int_to_arm64_bit_field(v_0.aux_int)
        let x = v_0.args[0]
        if not (bfc.width() <= 8) {
            break
        }
        v.reset(OP_ARM64_UBFX)
        v.aux_int = arm64_bit_field_to_aux_int(bfc)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_mov_bload cmd/compile/internal/ssa.rewriteValueARM64_OpARM64MOVBload
function rewrite_value_arm64_op_arm64_mov_bload(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let b = v.block
    let config = b.func.config
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_ARM64_AD_DCONST {
            break
        }
        let off2 = aux_int_to_int64(v_0.aux_int)
        let ptr = v_0.args[0]
        let mem = v_1
        if not (is32_bit((off1 as int64) + off2) and (ptr.op != OP_SB or not config.ctxt_field.flag_dynlink)) {
            break
        }
        v.reset(OP_ARM64_MOV_BLOAD)
        v.aux_int = int32_to_aux_int(off1 + (off2 as int32))
        v.aux = sym_to_aux(sym)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_ARM64_ADD {
            break
        }
        let idx = v_0.args[1]
        let ptr = v_0.args[0]
        let mem = v_1
        if not (off == 0 and sym == nil) {
            break
        }
        v.reset(OP_ARM64_MOV_BLOADIDX)
        v.add_arg3(ptr, idx, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP_ARM64_MOV_DADDR {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let ptr = v_0.args[0]
        let mem = v_1
        if not (can_merge_sym(sym1, sym2) and is32_bit((off1 as int64) + (off2 as int64)) and (ptr.op != OP_SB or not config.ctxt_field.flag_dynlink)) {
            break
        }
        v.reset(OP_ARM64_MOV_BLOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_SB or not sym_is_ro(sym) {
            break
        }
        v.reset(OP_ARM64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(read8(sym, off as int64) as int8 as int64)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_mov_bloadidx cmd/compile/internal/ssa.rewriteValueARM64_OpARM64MOVBloadidx
function rewrite_value_arm64_op_arm64_mov_bloadidx(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let ptr = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        let mem = v_2
        if not is32_bit(c) {
            break
        }
        v.reset(OP_ARM64_MOV_BLOAD)
        v.aux_int = int32_to_aux_int(c as int32)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let ptr = v_1
        let mem = v_2
        if not is32_bit(c) {
            break
        }
        v.reset(OP_ARM64_MOV_BLOAD)
        v.aux_int = int32_to_aux_int(c as int32)
        v.add_arg2(ptr, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_mov_breg cmd/compile/internal/ssa.rewriteValueARM64_OpARM64MOVBreg
function rewrite_value_arm64_op_arm64_mov_breg(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        v.reset(OP_ARM64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(c as int8 as int64)
        return true
    }
    loop {
        let x = v_0
        if not (v.type.size() <= 1) {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let t = v.type
        if v_0.op != OP_ARM64_AN_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let x = v_0.args[0]
        if not ((c as uint64) & (0xffffffffffffff80 as uint64) == 0) {
            break
        }
        v.reset(OP_ARM64_AN_DCONST)
        v.type = t
        v.aux_int = int64_to_aux_int(c)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_SL_LCONST {
            break
        }
        let lc = aux_int_to_int64(v_0.aux_int)
        let x = v_0.args[0]
        if not (lc < 8) {
            break
        }
        v.reset(OP_ARM64_SBFIZ)
        v.aux_int = arm64_bit_field_to_aux_int(arm_bf_aux_int(lc, 8 - lc))
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_SBFX {
            break
        }
        let bfc = aux_int_to_arm64_bit_field(v_0.aux_int)
        let x = v_0.args[0]
        if not (bfc.width() <= 8) {
            break
        }
        v.reset(OP_ARM64_SBFX)
        v.aux_int = arm64_bit_field_to_aux_int(bfc)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_mov_bstore cmd/compile/internal/ssa.rewriteValueARM64_OpARM64MOVBstore
function rewrite_value_arm64_op_arm64_mov_bstore(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let b = v.block
    let config = b.func.config
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_ARM64_AD_DCONST {
            break
        }
        let off2 = aux_int_to_int64(v_0.aux_int)
        let ptr = v_0.args[0]
        let val = v_1
        let mem = v_2
        if not (is32_bit((off1 as int64) + off2) and (ptr.op != OP_SB or not config.ctxt_field.flag_dynlink)) {
            break
        }
        v.reset(OP_ARM64_MOV_BSTORE)
        v.aux_int = int32_to_aux_int(off1 + (off2 as int32))
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, val, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_ARM64_ADD {
            break
        }
        let idx = v_0.args[1]
        let ptr = v_0.args[0]
        let val = v_1
        let mem = v_2
        if not (off == 0 and sym == nil) {
            break
        }
        v.reset(OP_ARM64_MOV_BSTOREIDX)
        v.add_arg4(ptr, idx, val, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP_ARM64_MOV_DADDR {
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
        v.reset(OP_ARM64_MOV_BSTORE)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg3(ptr, val, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_ARM64_MOV_BREG {
            break
        }
        let x = v_1.args[0]
        let mem = v_2
        v.reset(OP_ARM64_MOV_BSTORE)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, x, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_ARM64_MOVB_UREG {
            break
        }
        let x = v_1.args[0]
        let mem = v_2
        v.reset(OP_ARM64_MOV_BSTORE)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, x, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_ARM64_MOV_HREG {
            break
        }
        let x = v_1.args[0]
        let mem = v_2
        v.reset(OP_ARM64_MOV_BSTORE)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, x, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_ARM64_MOVH_UREG {
            break
        }
        let x = v_1.args[0]
        let mem = v_2
        v.reset(OP_ARM64_MOV_BSTORE)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, x, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_ARM64_MOV_WREG {
            break
        }
        let x = v_1.args[0]
        let mem = v_2
        v.reset(OP_ARM64_MOV_BSTORE)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, x, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_ARM64_MOVW_UREG {
            break
        }
        let x = v_1.args[0]
        let mem = v_2
        v.reset(OP_ARM64_MOV_BSTORE)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, x, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_mov_bstoreidx cmd/compile/internal/ssa.rewriteValueARM64_OpARM64MOVBstoreidx
function rewrite_value_arm64_op_arm64_mov_bstoreidx(mutable v: &Value) -> boolean {
    let v_3 = v.args[3]
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let ptr = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        let val = v_2
        let mem = v_3
        if not is32_bit(c) {
            break
        }
        v.reset(OP_ARM64_MOV_BSTORE)
        v.aux_int = int32_to_aux_int(c as int32)
        v.add_arg3(ptr, val, mem)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let idx = v_1
        let val = v_2
        let mem = v_3
        if not is32_bit(c) {
            break
        }
        v.reset(OP_ARM64_MOV_BSTORE)
        v.aux_int = int32_to_aux_int(c as int32)
        v.add_arg3(idx, val, mem)
        return true
    }
    loop {
        let ptr = v_0
        let idx = v_1
        if v_2.op != OP_ARM64_MOV_BREG {
            break
        }
        let x = v_2.args[0]
        let mem = v_3
        v.reset(OP_ARM64_MOV_BSTOREIDX)
        v.add_arg4(ptr, idx, x, mem)
        return true
    }
    loop {
        let ptr = v_0
        let idx = v_1
        if v_2.op != OP_ARM64_MOVB_UREG {
            break
        }
        let x = v_2.args[0]
        let mem = v_3
        v.reset(OP_ARM64_MOV_BSTOREIDX)
        v.add_arg4(ptr, idx, x, mem)
        return true
    }
    loop {
        let ptr = v_0
        let idx = v_1
        if v_2.op != OP_ARM64_MOV_HREG {
            break
        }
        let x = v_2.args[0]
        let mem = v_3
        v.reset(OP_ARM64_MOV_BSTOREIDX)
        v.add_arg4(ptr, idx, x, mem)
        return true
    }
    loop {
        let ptr = v_0
        let idx = v_1
        if v_2.op != OP_ARM64_MOVH_UREG {
            break
        }
        let x = v_2.args[0]
        let mem = v_3
        v.reset(OP_ARM64_MOV_BSTOREIDX)
        v.add_arg4(ptr, idx, x, mem)
        return true
    }
    loop {
        let ptr = v_0
        let idx = v_1
        if v_2.op != OP_ARM64_MOV_WREG {
            break
        }
        let x = v_2.args[0]
        let mem = v_3
        v.reset(OP_ARM64_MOV_BSTOREIDX)
        v.add_arg4(ptr, idx, x, mem)
        return true
    }
    loop {
        let ptr = v_0
        let idx = v_1
        if v_2.op != OP_ARM64_MOVW_UREG {
            break
        }
        let x = v_2.args[0]
        let mem = v_3
        v.reset(OP_ARM64_MOV_BSTOREIDX)
        v.add_arg4(ptr, idx, x, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_mov_dload cmd/compile/internal/ssa.rewriteValueARM64_OpARM64MOVDload
function rewrite_value_arm64_op_arm64_mov_dload(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let b = v.block
    let config = b.func.config
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_ARM64_FMOV_DSTORE or aux_int_to_int32(v_1.aux_int) != off or aux_to_sym(v_1.aux) != sym {
            break
        }
        let val = v_1.args[1]
        if ptr != v_1.args[0] {
            break
        }
        v.reset(OP_ARM64_FMOV_DFPGP)
        v.add_arg(val)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_ARM64_AD_DCONST {
            break
        }
        let off2 = aux_int_to_int64(v_0.aux_int)
        let ptr = v_0.args[0]
        let mem = v_1
        if not (is32_bit((off1 as int64) + off2) and (ptr.op != OP_SB or not config.ctxt_field.flag_dynlink)) {
            break
        }
        v.reset(OP_ARM64_MOV_DLOAD)
        v.aux_int = int32_to_aux_int(off1 + (off2 as int32))
        v.aux = sym_to_aux(sym)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_ARM64_ADD {
            break
        }
        let idx = v_0.args[1]
        let ptr = v_0.args[0]
        let mem = v_1
        if not (off == 0 and sym == nil) {
            break
        }
        v.reset(OP_ARM64_MOV_DLOADIDX)
        v.add_arg3(ptr, idx, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_ARM64_AD_DSHIFT_LL or aux_int_to_int64(v_0.aux_int) != 3 {
            break
        }
        let idx = v_0.args[1]
        let ptr = v_0.args[0]
        let mem = v_1
        if not (off == 0 and sym == nil) {
            break
        }
        v.reset(OP_ARM64_MOV_DLOADIDX8)
        v.add_arg3(ptr, idx, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP_ARM64_MOV_DADDR {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let ptr = v_0.args[0]
        let mem = v_1
        if not (can_merge_sym(sym1, sym2) and is32_bit((off1 as int64) + (off2 as int64)) and (ptr.op != OP_SB or not config.ctxt_field.flag_dynlink)) {
            break
        }
        v.reset(OP_ARM64_MOV_DLOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_SB or not sym_is_ro(sym) {
            break
        }
        v.reset(OP_ARM64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(read64(sym, off as int64, config.ctxt_field.arch.arch.byte_order) as int64)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_mov_dloadidx cmd/compile/internal/ssa.rewriteValueARM64_OpARM64MOVDloadidx
function rewrite_value_arm64_op_arm64_mov_dloadidx(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let ptr = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        let mem = v_2
        if not is32_bit(c) {
            break
        }
        v.reset(OP_ARM64_MOV_DLOAD)
        v.aux_int = int32_to_aux_int(c as int32)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let ptr = v_1
        let mem = v_2
        if not is32_bit(c) {
            break
        }
        v.reset(OP_ARM64_MOV_DLOAD)
        v.aux_int = int32_to_aux_int(c as int32)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let ptr = v_0
        if v_1.op != OP_ARM64_SL_LCONST or aux_int_to_int64(v_1.aux_int) != 3 {
            break
        }
        let idx = v_1.args[0]
        let mem = v_2
        v.reset(OP_ARM64_MOV_DLOADIDX8)
        v.add_arg3(ptr, idx, mem)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_SL_LCONST or aux_int_to_int64(v_0.aux_int) != 3 {
            break
        }
        let idx = v_0.args[0]
        let ptr = v_1
        let mem = v_2
        v.reset(OP_ARM64_MOV_DLOADIDX8)
        v.add_arg3(ptr, idx, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_mov_dloadidx8 cmd/compile/internal/ssa.rewriteValueARM64_OpARM64MOVDloadidx8
function rewrite_value_arm64_op_arm64_mov_dloadidx8(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let ptr = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        let mem = v_2
        if not is32_bit(c << 3) {
            break
        }
        v.reset(OP_ARM64_MOV_DLOAD)
        v.aux_int = int32_to_aux_int((c as int32) << 3)
        v.add_arg2(ptr, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_mov_dnop cmd/compile/internal/ssa.rewriteValueARM64_OpARM64MOVDnop
function rewrite_value_arm64_op_arm64_mov_dnop(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        v.reset(OP_ARM64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(c)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_mov_dreg cmd/compile/internal/ssa.rewriteValueARM64_OpARM64MOVDreg
function rewrite_value_arm64_op_arm64_mov_dreg(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if not (x.uses == 1) {
            break
        }
        v.reset(OP_ARM64_MOV_DNOP)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        v.reset(OP_ARM64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(c)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_mov_dstore cmd/compile/internal/ssa.rewriteValueARM64_OpARM64MOVDstore
function rewrite_value_arm64_op_arm64_mov_dstore(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let b = v.block
    let config = b.func.config
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_ARM64_FMOV_DFPGP {
            break
        }
        let val = v_1.args[0]
        let mem = v_2
        v.reset(OP_ARM64_FMOV_DSTORE)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, val, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_ARM64_AD_DCONST {
            break
        }
        let off2 = aux_int_to_int64(v_0.aux_int)
        let ptr = v_0.args[0]
        let val = v_1
        let mem = v_2
        if not (is32_bit((off1 as int64) + off2) and (ptr.op != OP_SB or not config.ctxt_field.flag_dynlink)) {
            break
        }
        v.reset(OP_ARM64_MOV_DSTORE)
        v.aux_int = int32_to_aux_int(off1 + (off2 as int32))
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, val, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_ARM64_ADD {
            break
        }
        let idx = v_0.args[1]
        let ptr = v_0.args[0]
        let val = v_1
        let mem = v_2
        if not (off == 0 and sym == nil) {
            break
        }
        v.reset(OP_ARM64_MOV_DSTOREIDX)
        v.add_arg4(ptr, idx, val, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_ARM64_AD_DSHIFT_LL or aux_int_to_int64(v_0.aux_int) != 3 {
            break
        }
        let idx = v_0.args[1]
        let ptr = v_0.args[0]
        let val = v_1
        let mem = v_2
        if not (off == 0 and sym == nil) {
            break
        }
        v.reset(OP_ARM64_MOV_DSTOREIDX8)
        v.add_arg4(ptr, idx, val, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP_ARM64_MOV_DADDR {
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
        v.reset(OP_ARM64_MOV_DSTORE)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg3(ptr, val, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_mov_dstoreidx cmd/compile/internal/ssa.rewriteValueARM64_OpARM64MOVDstoreidx
function rewrite_value_arm64_op_arm64_mov_dstoreidx(mutable v: &Value) -> boolean {
    let v_3 = v.args[3]
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let ptr = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        let val = v_2
        let mem = v_3
        if not is32_bit(c) {
            break
        }
        v.reset(OP_ARM64_MOV_DSTORE)
        v.aux_int = int32_to_aux_int(c as int32)
        v.add_arg3(ptr, val, mem)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let idx = v_1
        let val = v_2
        let mem = v_3
        if not is32_bit(c) {
            break
        }
        v.reset(OP_ARM64_MOV_DSTORE)
        v.aux_int = int32_to_aux_int(c as int32)
        v.add_arg3(idx, val, mem)
        return true
    }
    loop {
        let ptr = v_0
        if v_1.op != OP_ARM64_SL_LCONST or aux_int_to_int64(v_1.aux_int) != 3 {
            break
        }
        let idx = v_1.args[0]
        let val = v_2
        let mem = v_3
        v.reset(OP_ARM64_MOV_DSTOREIDX8)
        v.add_arg4(ptr, idx, val, mem)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_SL_LCONST or aux_int_to_int64(v_0.aux_int) != 3 {
            break
        }
        let idx = v_0.args[0]
        let ptr = v_1
        let val = v_2
        let mem = v_3
        v.reset(OP_ARM64_MOV_DSTOREIDX8)
        v.add_arg4(ptr, idx, val, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_mov_dstoreidx8 cmd/compile/internal/ssa.rewriteValueARM64_OpARM64MOVDstoreidx8
function rewrite_value_arm64_op_arm64_mov_dstoreidx8(mutable v: &Value) -> boolean {
    let v_3 = v.args[3]
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let ptr = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        let val = v_2
        let mem = v_3
        if not is32_bit(c << 3) {
            break
        }
        v.reset(OP_ARM64_MOV_DSTORE)
        v.aux_int = int32_to_aux_int((c as int32) << 3)
        v.add_arg3(ptr, val, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_movh_uload cmd/compile/internal/ssa.rewriteValueARM64_OpARM64MOVHUload
function rewrite_value_arm64_op_arm64_movh_uload(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let b = v.block
    let config = b.func.config
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_ARM64_AD_DCONST {
            break
        }
        let off2 = aux_int_to_int64(v_0.aux_int)
        let ptr = v_0.args[0]
        let mem = v_1
        if not (is32_bit((off1 as int64) + off2) and (ptr.op != OP_SB or not config.ctxt_field.flag_dynlink)) {
            break
        }
        v.reset(OP_ARM64_MOVH_ULOAD)
        v.aux_int = int32_to_aux_int(off1 + (off2 as int32))
        v.aux = sym_to_aux(sym)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_ARM64_ADD {
            break
        }
        let idx = v_0.args[1]
        let ptr = v_0.args[0]
        let mem = v_1
        if not (off == 0 and sym == nil) {
            break
        }
        v.reset(OP_ARM64_MOVH_ULOADIDX)
        v.add_arg3(ptr, idx, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_ARM64_AD_DSHIFT_LL or aux_int_to_int64(v_0.aux_int) != 1 {
            break
        }
        let idx = v_0.args[1]
        let ptr = v_0.args[0]
        let mem = v_1
        if not (off == 0 and sym == nil) {
            break
        }
        v.reset(OP_ARM64_MOVH_ULOADIDX2)
        v.add_arg3(ptr, idx, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP_ARM64_MOV_DADDR {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let ptr = v_0.args[0]
        let mem = v_1
        if not (can_merge_sym(sym1, sym2) and is32_bit((off1 as int64) + (off2 as int64)) and (ptr.op != OP_SB or not config.ctxt_field.flag_dynlink)) {
            break
        }
        v.reset(OP_ARM64_MOVH_ULOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_SB or not sym_is_ro(sym) {
            break
        }
        v.reset(OP_ARM64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(read16(sym, off as int64, config.ctxt_field.arch.arch.byte_order) as int64)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_movh_uloadidx cmd/compile/internal/ssa.rewriteValueARM64_OpARM64MOVHUloadidx
function rewrite_value_arm64_op_arm64_movh_uloadidx(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let ptr = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        let mem = v_2
        if not is32_bit(c) {
            break
        }
        v.reset(OP_ARM64_MOVH_ULOAD)
        v.aux_int = int32_to_aux_int(c as int32)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let ptr = v_1
        let mem = v_2
        if not is32_bit(c) {
            break
        }
        v.reset(OP_ARM64_MOVH_ULOAD)
        v.aux_int = int32_to_aux_int(c as int32)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let ptr = v_0
        if v_1.op != OP_ARM64_SL_LCONST or aux_int_to_int64(v_1.aux_int) != 1 {
            break
        }
        let idx = v_1.args[0]
        let mem = v_2
        v.reset(OP_ARM64_MOVH_ULOADIDX2)
        v.add_arg3(ptr, idx, mem)
        return true
    }
    loop {
        let ptr = v_0
        if v_1.op != OP_ARM64_ADD {
            break
        }
        let idx = v_1.args[1]
        if idx != v_1.args[0] {
            break
        }
        let mem = v_2
        v.reset(OP_ARM64_MOVH_ULOADIDX2)
        v.add_arg3(ptr, idx, mem)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_ADD {
            break
        }
        let idx = v_0.args[1]
        if idx != v_0.args[0] {
            break
        }
        let ptr = v_1
        let mem = v_2
        v.reset(OP_ARM64_MOVH_ULOADIDX2)
        v.add_arg3(ptr, idx, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_movh_uloadidx2 cmd/compile/internal/ssa.rewriteValueARM64_OpARM64MOVHUloadidx2
function rewrite_value_arm64_op_arm64_movh_uloadidx2(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let ptr = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        let mem = v_2
        if not is32_bit(c << 1) {
            break
        }
        v.reset(OP_ARM64_MOVH_ULOAD)
        v.aux_int = int32_to_aux_int((c as int32) << 1)
        v.add_arg2(ptr, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_movh_ureg cmd/compile/internal/ssa.rewriteValueARM64_OpARM64MOVHUreg
function rewrite_value_arm64_op_arm64_movh_ureg(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP_ARM64_AN_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let x = v_0.args[0]
        v.reset(OP_ARM64_AN_DCONST)
        v.aux_int = int64_to_aux_int(c & ((1 << 16) - 1))
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        v.reset(OP_ARM64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(c as uint16 as int64)
        return true
    }
    loop {
        let x = v_0
        if not (v.type.size() <= 2) {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_SL_LCONST {
            break
        }
        let lc = aux_int_to_int64(v_0.aux_int)
        if not (lc >= 16) {
            break
        }
        v.reset(OP_ARM64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(0)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_SL_LCONST {
            break
        }
        let lc = aux_int_to_int64(v_0.aux_int)
        let x = v_0.args[0]
        if not (lc < 16) {
            break
        }
        v.reset(OP_ARM64_UBFIZ)
        v.aux_int = arm64_bit_field_to_aux_int(arm_bf_aux_int(lc, 16 - lc))
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_SR_LCONST {
            break
        }
        let rc = aux_int_to_int64(v_0.aux_int)
        let x = v_0.args[0]
        if not (rc < 16) {
            break
        }
        v.reset(OP_ARM64_UBFX)
        v.aux_int = arm64_bit_field_to_aux_int(arm_bf_aux_int(rc, 16))
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_UBFX {
            break
        }
        let bfc = aux_int_to_arm64_bit_field(v_0.aux_int)
        let x = v_0.args[0]
        if not (bfc.width() <= 16) {
            break
        }
        v.reset(OP_ARM64_UBFX)
        v.aux_int = arm64_bit_field_to_aux_int(bfc)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_mov_hload cmd/compile/internal/ssa.rewriteValueARM64_OpARM64MOVHload
function rewrite_value_arm64_op_arm64_mov_hload(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let b = v.block
    let config = b.func.config
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_ARM64_AD_DCONST {
            break
        }
        let off2 = aux_int_to_int64(v_0.aux_int)
        let ptr = v_0.args[0]
        let mem = v_1
        if not (is32_bit((off1 as int64) + off2) and (ptr.op != OP_SB or not config.ctxt_field.flag_dynlink)) {
            break
        }
        v.reset(OP_ARM64_MOV_HLOAD)
        v.aux_int = int32_to_aux_int(off1 + (off2 as int32))
        v.aux = sym_to_aux(sym)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_ARM64_ADD {
            break
        }
        let idx = v_0.args[1]
        let ptr = v_0.args[0]
        let mem = v_1
        if not (off == 0 and sym == nil) {
            break
        }
        v.reset(OP_ARM64_MOV_HLOADIDX)
        v.add_arg3(ptr, idx, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_ARM64_AD_DSHIFT_LL or aux_int_to_int64(v_0.aux_int) != 1 {
            break
        }
        let idx = v_0.args[1]
        let ptr = v_0.args[0]
        let mem = v_1
        if not (off == 0 and sym == nil) {
            break
        }
        v.reset(OP_ARM64_MOV_HLOADIDX2)
        v.add_arg3(ptr, idx, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP_ARM64_MOV_DADDR {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let ptr = v_0.args[0]
        let mem = v_1
        if not (can_merge_sym(sym1, sym2) and is32_bit((off1 as int64) + (off2 as int64)) and (ptr.op != OP_SB or not config.ctxt_field.flag_dynlink)) {
            break
        }
        v.reset(OP_ARM64_MOV_HLOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_SB or not sym_is_ro(sym) {
            break
        }
        v.reset(OP_ARM64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(read16(sym, off as int64, config.ctxt_field.arch.arch.byte_order) as int16 as int64)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_mov_hloadidx cmd/compile/internal/ssa.rewriteValueARM64_OpARM64MOVHloadidx
function rewrite_value_arm64_op_arm64_mov_hloadidx(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let ptr = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        let mem = v_2
        if not is32_bit(c) {
            break
        }
        v.reset(OP_ARM64_MOV_HLOAD)
        v.aux_int = int32_to_aux_int(c as int32)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let ptr = v_1
        let mem = v_2
        if not is32_bit(c) {
            break
        }
        v.reset(OP_ARM64_MOV_HLOAD)
        v.aux_int = int32_to_aux_int(c as int32)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let ptr = v_0
        if v_1.op != OP_ARM64_SL_LCONST or aux_int_to_int64(v_1.aux_int) != 1 {
            break
        }
        let idx = v_1.args[0]
        let mem = v_2
        v.reset(OP_ARM64_MOV_HLOADIDX2)
        v.add_arg3(ptr, idx, mem)
        return true
    }
    loop {
        let ptr = v_0
        if v_1.op != OP_ARM64_ADD {
            break
        }
        let idx = v_1.args[1]
        if idx != v_1.args[0] {
            break
        }
        let mem = v_2
        v.reset(OP_ARM64_MOV_HLOADIDX2)
        v.add_arg3(ptr, idx, mem)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_ADD {
            break
        }
        let idx = v_0.args[1]
        if idx != v_0.args[0] {
            break
        }
        let ptr = v_1
        let mem = v_2
        v.reset(OP_ARM64_MOV_HLOADIDX2)
        v.add_arg3(ptr, idx, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_mov_hloadidx2 cmd/compile/internal/ssa.rewriteValueARM64_OpARM64MOVHloadidx2
function rewrite_value_arm64_op_arm64_mov_hloadidx2(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let ptr = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        let mem = v_2
        if not is32_bit(c << 1) {
            break
        }
        v.reset(OP_ARM64_MOV_HLOAD)
        v.aux_int = int32_to_aux_int((c as int32) << 1)
        v.add_arg2(ptr, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_mov_hreg cmd/compile/internal/ssa.rewriteValueARM64_OpARM64MOVHreg
function rewrite_value_arm64_op_arm64_mov_hreg(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        v.reset(OP_ARM64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(c as int16 as int64)
        return true
    }
    loop {
        let x = v_0
        if not (v.type.size() <= 2) {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let t = v.type
        if v_0.op != OP_ARM64_AN_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let x = v_0.args[0]
        if not ((c as uint64) & (0xffffffffffff8000 as uint64) == 0) {
            break
        }
        v.reset(OP_ARM64_AN_DCONST)
        v.type = t
        v.aux_int = int64_to_aux_int(c)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_SL_LCONST {
            break
        }
        let lc = aux_int_to_int64(v_0.aux_int)
        let x = v_0.args[0]
        if not (lc < 16) {
            break
        }
        v.reset(OP_ARM64_SBFIZ)
        v.aux_int = arm64_bit_field_to_aux_int(arm_bf_aux_int(lc, 16 - lc))
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_SBFX {
            break
        }
        let bfc = aux_int_to_arm64_bit_field(v_0.aux_int)
        let x = v_0.args[0]
        if not (bfc.width() <= 16) {
            break
        }
        v.reset(OP_ARM64_SBFX)
        v.aux_int = arm64_bit_field_to_aux_int(bfc)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_mov_hstore cmd/compile/internal/ssa.rewriteValueARM64_OpARM64MOVHstore
function rewrite_value_arm64_op_arm64_mov_hstore(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let b = v.block
    let config = b.func.config
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_ARM64_AD_DCONST {
            break
        }
        let off2 = aux_int_to_int64(v_0.aux_int)
        let ptr = v_0.args[0]
        let val = v_1
        let mem = v_2
        if not (is32_bit((off1 as int64) + off2) and (ptr.op != OP_SB or not config.ctxt_field.flag_dynlink)) {
            break
        }
        v.reset(OP_ARM64_MOV_HSTORE)
        v.aux_int = int32_to_aux_int(off1 + (off2 as int32))
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, val, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_ARM64_ADD {
            break
        }
        let idx = v_0.args[1]
        let ptr = v_0.args[0]
        let val = v_1
        let mem = v_2
        if not (off == 0 and sym == nil) {
            break
        }
        v.reset(OP_ARM64_MOV_HSTOREIDX)
        v.add_arg4(ptr, idx, val, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_ARM64_AD_DSHIFT_LL or aux_int_to_int64(v_0.aux_int) != 1 {
            break
        }
        let idx = v_0.args[1]
        let ptr = v_0.args[0]
        let val = v_1
        let mem = v_2
        if not (off == 0 and sym == nil) {
            break
        }
        v.reset(OP_ARM64_MOV_HSTOREIDX2)
        v.add_arg4(ptr, idx, val, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP_ARM64_MOV_DADDR {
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
        v.reset(OP_ARM64_MOV_HSTORE)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg3(ptr, val, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_ARM64_MOV_HREG {
            break
        }
        let x = v_1.args[0]
        let mem = v_2
        v.reset(OP_ARM64_MOV_HSTORE)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, x, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_ARM64_MOVH_UREG {
            break
        }
        let x = v_1.args[0]
        let mem = v_2
        v.reset(OP_ARM64_MOV_HSTORE)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, x, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_ARM64_MOV_WREG {
            break
        }
        let x = v_1.args[0]
        let mem = v_2
        v.reset(OP_ARM64_MOV_HSTORE)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, x, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_ARM64_MOVW_UREG {
            break
        }
        let x = v_1.args[0]
        let mem = v_2
        v.reset(OP_ARM64_MOV_HSTORE)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, x, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_mov_hstoreidx cmd/compile/internal/ssa.rewriteValueARM64_OpARM64MOVHstoreidx
function rewrite_value_arm64_op_arm64_mov_hstoreidx(mutable v: &Value) -> boolean {
    let v_3 = v.args[3]
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let ptr = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        let val = v_2
        let mem = v_3
        if not is32_bit(c) {
            break
        }
        v.reset(OP_ARM64_MOV_HSTORE)
        v.aux_int = int32_to_aux_int(c as int32)
        v.add_arg3(ptr, val, mem)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let idx = v_1
        let val = v_2
        let mem = v_3
        if not is32_bit(c) {
            break
        }
        v.reset(OP_ARM64_MOV_HSTORE)
        v.aux_int = int32_to_aux_int(c as int32)
        v.add_arg3(idx, val, mem)
        return true
    }
    loop {
        let ptr = v_0
        if v_1.op != OP_ARM64_SL_LCONST or aux_int_to_int64(v_1.aux_int) != 1 {
            break
        }
        let idx = v_1.args[0]
        let val = v_2
        let mem = v_3
        v.reset(OP_ARM64_MOV_HSTOREIDX2)
        v.add_arg4(ptr, idx, val, mem)
        return true
    }
    loop {
        let ptr = v_0
        if v_1.op != OP_ARM64_ADD {
            break
        }
        let idx = v_1.args[1]
        if idx != v_1.args[0] {
            break
        }
        let val = v_2
        let mem = v_3
        v.reset(OP_ARM64_MOV_HSTOREIDX2)
        v.add_arg4(ptr, idx, val, mem)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_SL_LCONST or aux_int_to_int64(v_0.aux_int) != 1 {
            break
        }
        let idx = v_0.args[0]
        let ptr = v_1
        let val = v_2
        let mem = v_3
        v.reset(OP_ARM64_MOV_HSTOREIDX2)
        v.add_arg4(ptr, idx, val, mem)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_ADD {
            break
        }
        let idx = v_0.args[1]
        if idx != v_0.args[0] {
            break
        }
        let ptr = v_1
        let val = v_2
        let mem = v_3
        v.reset(OP_ARM64_MOV_HSTOREIDX2)
        v.add_arg4(ptr, idx, val, mem)
        return true
    }
    loop {
        let ptr = v_0
        let idx = v_1
        if v_2.op != OP_ARM64_MOV_HREG {
            break
        }
        let x = v_2.args[0]
        let mem = v_3
        v.reset(OP_ARM64_MOV_HSTOREIDX)
        v.add_arg4(ptr, idx, x, mem)
        return true
    }
    loop {
        let ptr = v_0
        let idx = v_1
        if v_2.op != OP_ARM64_MOVH_UREG {
            break
        }
        let x = v_2.args[0]
        let mem = v_3
        v.reset(OP_ARM64_MOV_HSTOREIDX)
        v.add_arg4(ptr, idx, x, mem)
        return true
    }
    loop {
        let ptr = v_0
        let idx = v_1
        if v_2.op != OP_ARM64_MOV_WREG {
            break
        }
        let x = v_2.args[0]
        let mem = v_3
        v.reset(OP_ARM64_MOV_HSTOREIDX)
        v.add_arg4(ptr, idx, x, mem)
        return true
    }
    loop {
        let ptr = v_0
        let idx = v_1
        if v_2.op != OP_ARM64_MOVW_UREG {
            break
        }
        let x = v_2.args[0]
        let mem = v_3
        v.reset(OP_ARM64_MOV_HSTOREIDX)
        v.add_arg4(ptr, idx, x, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_mov_hstoreidx2 cmd/compile/internal/ssa.rewriteValueARM64_OpARM64MOVHstoreidx2
function rewrite_value_arm64_op_arm64_mov_hstoreidx2(mutable v: &Value) -> boolean {
    let v_3 = v.args[3]
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let ptr = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        let val = v_2
        let mem = v_3
        if not is32_bit(c << 1) {
            break
        }
        v.reset(OP_ARM64_MOV_HSTORE)
        v.aux_int = int32_to_aux_int((c as int32) << 1)
        v.add_arg3(ptr, val, mem)
        return true
    }
    loop {
        let ptr = v_0
        let idx = v_1
        if v_2.op != OP_ARM64_MOV_HREG {
            break
        }
        let x = v_2.args[0]
        let mem = v_3
        v.reset(OP_ARM64_MOV_HSTOREIDX2)
        v.add_arg4(ptr, idx, x, mem)
        return true
    }
    loop {
        let ptr = v_0
        let idx = v_1
        if v_2.op != OP_ARM64_MOVH_UREG {
            break
        }
        let x = v_2.args[0]
        let mem = v_3
        v.reset(OP_ARM64_MOV_HSTOREIDX2)
        v.add_arg4(ptr, idx, x, mem)
        return true
    }
    loop {
        let ptr = v_0
        let idx = v_1
        if v_2.op != OP_ARM64_MOV_WREG {
            break
        }
        let x = v_2.args[0]
        let mem = v_3
        v.reset(OP_ARM64_MOV_HSTOREIDX2)
        v.add_arg4(ptr, idx, x, mem)
        return true
    }
    loop {
        let ptr = v_0
        let idx = v_1
        if v_2.op != OP_ARM64_MOVW_UREG {
            break
        }
        let x = v_2.args[0]
        let mem = v_3
        v.reset(OP_ARM64_MOV_HSTOREIDX2)
        v.add_arg4(ptr, idx, x, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_movw_uload cmd/compile/internal/ssa.rewriteValueARM64_OpARM64MOVWUload
function rewrite_value_arm64_op_arm64_movw_uload(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let b = v.block
    let config = b.func.config
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_ARM64_FMOV_SSTORE or aux_int_to_int32(v_1.aux_int) != off or aux_to_sym(v_1.aux) != sym {
            break
        }
        let val = v_1.args[1]
        if ptr != v_1.args[0] {
            break
        }
        v.reset(OP_ARM64_FMOV_SFPGP)
        v.add_arg(val)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_ARM64_AD_DCONST {
            break
        }
        let off2 = aux_int_to_int64(v_0.aux_int)
        let ptr = v_0.args[0]
        let mem = v_1
        if not (is32_bit((off1 as int64) + off2) and (ptr.op != OP_SB or not config.ctxt_field.flag_dynlink)) {
            break
        }
        v.reset(OP_ARM64_MOVW_ULOAD)
        v.aux_int = int32_to_aux_int(off1 + (off2 as int32))
        v.aux = sym_to_aux(sym)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_ARM64_ADD {
            break
        }
        let idx = v_0.args[1]
        let ptr = v_0.args[0]
        let mem = v_1
        if not (off == 0 and sym == nil) {
            break
        }
        v.reset(OP_ARM64_MOVW_ULOADIDX)
        v.add_arg3(ptr, idx, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_ARM64_AD_DSHIFT_LL or aux_int_to_int64(v_0.aux_int) != 2 {
            break
        }
        let idx = v_0.args[1]
        let ptr = v_0.args[0]
        let mem = v_1
        if not (off == 0 and sym == nil) {
            break
        }
        v.reset(OP_ARM64_MOVW_ULOADIDX4)
        v.add_arg3(ptr, idx, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP_ARM64_MOV_DADDR {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let ptr = v_0.args[0]
        let mem = v_1
        if not (can_merge_sym(sym1, sym2) and is32_bit((off1 as int64) + (off2 as int64)) and (ptr.op != OP_SB or not config.ctxt_field.flag_dynlink)) {
            break
        }
        v.reset(OP_ARM64_MOVW_ULOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_SB or not sym_is_ro(sym) {
            break
        }
        v.reset(OP_ARM64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(read32(sym, off as int64, config.ctxt_field.arch.arch.byte_order) as int64)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_movw_uloadidx cmd/compile/internal/ssa.rewriteValueARM64_OpARM64MOVWUloadidx
function rewrite_value_arm64_op_arm64_movw_uloadidx(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let ptr = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        let mem = v_2
        if not is32_bit(c) {
            break
        }
        v.reset(OP_ARM64_MOVW_ULOAD)
        v.aux_int = int32_to_aux_int(c as int32)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let ptr = v_1
        let mem = v_2
        if not is32_bit(c) {
            break
        }
        v.reset(OP_ARM64_MOVW_ULOAD)
        v.aux_int = int32_to_aux_int(c as int32)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let ptr = v_0
        if v_1.op != OP_ARM64_SL_LCONST or aux_int_to_int64(v_1.aux_int) != 2 {
            break
        }
        let idx = v_1.args[0]
        let mem = v_2
        v.reset(OP_ARM64_MOVW_ULOADIDX4)
        v.add_arg3(ptr, idx, mem)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_SL_LCONST or aux_int_to_int64(v_0.aux_int) != 2 {
            break
        }
        let idx = v_0.args[0]
        let ptr = v_1
        let mem = v_2
        v.reset(OP_ARM64_MOVW_ULOADIDX4)
        v.add_arg3(ptr, idx, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_movw_uloadidx4 cmd/compile/internal/ssa.rewriteValueARM64_OpARM64MOVWUloadidx4
function rewrite_value_arm64_op_arm64_movw_uloadidx4(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let ptr = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        let mem = v_2
        if not is32_bit(c << 2) {
            break
        }
        v.reset(OP_ARM64_MOVW_ULOAD)
        v.aux_int = int32_to_aux_int((c as int32) << 2)
        v.add_arg2(ptr, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_movw_ureg cmd/compile/internal/ssa.rewriteValueARM64_OpARM64MOVWUreg
function rewrite_value_arm64_op_arm64_movw_ureg(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP_ARM64_AN_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let x = v_0.args[0]
        v.reset(OP_ARM64_AN_DCONST)
        v.aux_int = int64_to_aux_int(c & ((1 << 32) - 1))
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        v.reset(OP_ARM64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(c as uint32 as int64)
        return true
    }
    loop {
        let x = v_0
        if not (v.type.size() <= 4) {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_SL_LCONST {
            break
        }
        let lc = aux_int_to_int64(v_0.aux_int)
        if not (lc >= 32) {
            break
        }
        v.reset(OP_ARM64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(0)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_SL_LCONST {
            break
        }
        let lc = aux_int_to_int64(v_0.aux_int)
        let x = v_0.args[0]
        if not (lc < 32) {
            break
        }
        v.reset(OP_ARM64_UBFIZ)
        v.aux_int = arm64_bit_field_to_aux_int(arm_bf_aux_int(lc, 32 - lc))
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_SR_LCONST {
            break
        }
        let rc = aux_int_to_int64(v_0.aux_int)
        let x = v_0.args[0]
        if not (rc < 32) {
            break
        }
        v.reset(OP_ARM64_UBFX)
        v.aux_int = arm64_bit_field_to_aux_int(arm_bf_aux_int(rc, 32))
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_UBFX {
            break
        }
        let bfc = aux_int_to_arm64_bit_field(v_0.aux_int)
        let x = v_0.args[0]
        if not (bfc.width() <= 32) {
            break
        }
        v.reset(OP_ARM64_UBFX)
        v.aux_int = arm64_bit_field_to_aux_int(bfc)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_mov_wload cmd/compile/internal/ssa.rewriteValueARM64_OpARM64MOVWload
function rewrite_value_arm64_op_arm64_mov_wload(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let b = v.block
    let config = b.func.config
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_ARM64_AD_DCONST {
            break
        }
        let off2 = aux_int_to_int64(v_0.aux_int)
        let ptr = v_0.args[0]
        let mem = v_1
        if not (is32_bit((off1 as int64) + off2) and (ptr.op != OP_SB or not config.ctxt_field.flag_dynlink)) {
            break
        }
        v.reset(OP_ARM64_MOV_WLOAD)
        v.aux_int = int32_to_aux_int(off1 + (off2 as int32))
        v.aux = sym_to_aux(sym)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_ARM64_ADD {
            break
        }
        let idx = v_0.args[1]
        let ptr = v_0.args[0]
        let mem = v_1
        if not (off == 0 and sym == nil) {
            break
        }
        v.reset(OP_ARM64_MOV_WLOADIDX)
        v.add_arg3(ptr, idx, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_ARM64_AD_DSHIFT_LL or aux_int_to_int64(v_0.aux_int) != 2 {
            break
        }
        let idx = v_0.args[1]
        let ptr = v_0.args[0]
        let mem = v_1
        if not (off == 0 and sym == nil) {
            break
        }
        v.reset(OP_ARM64_MOV_WLOADIDX4)
        v.add_arg3(ptr, idx, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP_ARM64_MOV_DADDR {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let ptr = v_0.args[0]
        let mem = v_1
        if not (can_merge_sym(sym1, sym2) and is32_bit((off1 as int64) + (off2 as int64)) and (ptr.op != OP_SB or not config.ctxt_field.flag_dynlink)) {
            break
        }
        v.reset(OP_ARM64_MOV_WLOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_SB or not sym_is_ro(sym) {
            break
        }
        v.reset(OP_ARM64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(read32(sym, off as int64, config.ctxt_field.arch.arch.byte_order) as int32 as int64)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_mov_wloadidx cmd/compile/internal/ssa.rewriteValueARM64_OpARM64MOVWloadidx
function rewrite_value_arm64_op_arm64_mov_wloadidx(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let ptr = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        let mem = v_2
        if not is32_bit(c) {
            break
        }
        v.reset(OP_ARM64_MOV_WLOAD)
        v.aux_int = int32_to_aux_int(c as int32)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let ptr = v_1
        let mem = v_2
        if not is32_bit(c) {
            break
        }
        v.reset(OP_ARM64_MOV_WLOAD)
        v.aux_int = int32_to_aux_int(c as int32)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let ptr = v_0
        if v_1.op != OP_ARM64_SL_LCONST or aux_int_to_int64(v_1.aux_int) != 2 {
            break
        }
        let idx = v_1.args[0]
        let mem = v_2
        v.reset(OP_ARM64_MOV_WLOADIDX4)
        v.add_arg3(ptr, idx, mem)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_SL_LCONST or aux_int_to_int64(v_0.aux_int) != 2 {
            break
        }
        let idx = v_0.args[0]
        let ptr = v_1
        let mem = v_2
        v.reset(OP_ARM64_MOV_WLOADIDX4)
        v.add_arg3(ptr, idx, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_mov_wloadidx4 cmd/compile/internal/ssa.rewriteValueARM64_OpARM64MOVWloadidx4
function rewrite_value_arm64_op_arm64_mov_wloadidx4(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let ptr = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        let mem = v_2
        if not is32_bit(c << 2) {
            break
        }
        v.reset(OP_ARM64_MOV_WLOAD)
        v.aux_int = int32_to_aux_int((c as int32) << 2)
        v.add_arg2(ptr, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_mov_wreg cmd/compile/internal/ssa.rewriteValueARM64_OpARM64MOVWreg
function rewrite_value_arm64_op_arm64_mov_wreg(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        v.reset(OP_ARM64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(c as int32 as int64)
        return true
    }
    loop {
        let x = v_0
        if not (v.type.size() <= 4) {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let t = v.type
        if v_0.op != OP_ARM64_AN_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let x = v_0.args[0]
        if not ((c as uint64) & (0xffffffff80000000 as uint64) == 0) {
            break
        }
        v.reset(OP_ARM64_AN_DCONST)
        v.type = t
        v.aux_int = int64_to_aux_int(c)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_SL_LCONST {
            break
        }
        let lc = aux_int_to_int64(v_0.aux_int)
        let x = v_0.args[0]
        if not (lc < 32) {
            break
        }
        v.reset(OP_ARM64_SBFIZ)
        v.aux_int = arm64_bit_field_to_aux_int(arm_bf_aux_int(lc, 32 - lc))
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_SBFX {
            break
        }
        let bfc = aux_int_to_arm64_bit_field(v_0.aux_int)
        let x = v_0.args[0]
        if not (bfc.width() <= 32) {
            break
        }
        v.reset(OP_ARM64_SBFX)
        v.aux_int = arm64_bit_field_to_aux_int(bfc)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_mov_wstore cmd/compile/internal/ssa.rewriteValueARM64_OpARM64MOVWstore
function rewrite_value_arm64_op_arm64_mov_wstore(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let b = v.block
    let config = b.func.config
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_ARM64_FMOV_SFPGP {
            break
        }
        let val = v_1.args[0]
        let mem = v_2
        v.reset(OP_ARM64_FMOV_SSTORE)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, val, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_ARM64_AD_DCONST {
            break
        }
        let off2 = aux_int_to_int64(v_0.aux_int)
        let ptr = v_0.args[0]
        let val = v_1
        let mem = v_2
        if not (is32_bit((off1 as int64) + off2) and (ptr.op != OP_SB or not config.ctxt_field.flag_dynlink)) {
            break
        }
        v.reset(OP_ARM64_MOV_WSTORE)
        v.aux_int = int32_to_aux_int(off1 + (off2 as int32))
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, val, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_ARM64_ADD {
            break
        }
        let idx = v_0.args[1]
        let ptr = v_0.args[0]
        let val = v_1
        let mem = v_2
        if not (off == 0 and sym == nil) {
            break
        }
        v.reset(OP_ARM64_MOV_WSTOREIDX)
        v.add_arg4(ptr, idx, val, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_ARM64_AD_DSHIFT_LL or aux_int_to_int64(v_0.aux_int) != 2 {
            break
        }
        let idx = v_0.args[1]
        let ptr = v_0.args[0]
        let val = v_1
        let mem = v_2
        if not (off == 0 and sym == nil) {
            break
        }
        v.reset(OP_ARM64_MOV_WSTOREIDX4)
        v.add_arg4(ptr, idx, val, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP_ARM64_MOV_DADDR {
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
        v.reset(OP_ARM64_MOV_WSTORE)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg3(ptr, val, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_ARM64_MOV_WREG {
            break
        }
        let x = v_1.args[0]
        let mem = v_2
        v.reset(OP_ARM64_MOV_WSTORE)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, x, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_ARM64_MOVW_UREG {
            break
        }
        let x = v_1.args[0]
        let mem = v_2
        v.reset(OP_ARM64_MOV_WSTORE)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, x, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_mov_wstoreidx cmd/compile/internal/ssa.rewriteValueARM64_OpARM64MOVWstoreidx
function rewrite_value_arm64_op_arm64_mov_wstoreidx(mutable v: &Value) -> boolean {
    let v_3 = v.args[3]
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let ptr = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        let val = v_2
        let mem = v_3
        if not is32_bit(c) {
            break
        }
        v.reset(OP_ARM64_MOV_WSTORE)
        v.aux_int = int32_to_aux_int(c as int32)
        v.add_arg3(ptr, val, mem)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let idx = v_1
        let val = v_2
        let mem = v_3
        if not is32_bit(c) {
            break
        }
        v.reset(OP_ARM64_MOV_WSTORE)
        v.aux_int = int32_to_aux_int(c as int32)
        v.add_arg3(idx, val, mem)
        return true
    }
    loop {
        let ptr = v_0
        if v_1.op != OP_ARM64_SL_LCONST or aux_int_to_int64(v_1.aux_int) != 2 {
            break
        }
        let idx = v_1.args[0]
        let val = v_2
        let mem = v_3
        v.reset(OP_ARM64_MOV_WSTOREIDX4)
        v.add_arg4(ptr, idx, val, mem)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_SL_LCONST or aux_int_to_int64(v_0.aux_int) != 2 {
            break
        }
        let idx = v_0.args[0]
        let ptr = v_1
        let val = v_2
        let mem = v_3
        v.reset(OP_ARM64_MOV_WSTOREIDX4)
        v.add_arg4(ptr, idx, val, mem)
        return true
    }
    loop {
        let ptr = v_0
        let idx = v_1
        if v_2.op != OP_ARM64_MOV_WREG {
            break
        }
        let x = v_2.args[0]
        let mem = v_3
        v.reset(OP_ARM64_MOV_WSTOREIDX)
        v.add_arg4(ptr, idx, x, mem)
        return true
    }
    loop {
        let ptr = v_0
        let idx = v_1
        if v_2.op != OP_ARM64_MOVW_UREG {
            break
        }
        let x = v_2.args[0]
        let mem = v_3
        v.reset(OP_ARM64_MOV_WSTOREIDX)
        v.add_arg4(ptr, idx, x, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_mov_wstoreidx4 cmd/compile/internal/ssa.rewriteValueARM64_OpARM64MOVWstoreidx4
function rewrite_value_arm64_op_arm64_mov_wstoreidx4(mutable v: &Value) -> boolean {
    let v_3 = v.args[3]
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let ptr = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        let val = v_2
        let mem = v_3
        if not is32_bit(c << 2) {
            break
        }
        v.reset(OP_ARM64_MOV_WSTORE)
        v.aux_int = int32_to_aux_int((c as int32) << 2)
        v.add_arg3(ptr, val, mem)
        return true
    }
    loop {
        let ptr = v_0
        let idx = v_1
        if v_2.op != OP_ARM64_MOV_WREG {
            break
        }
        let x = v_2.args[0]
        let mem = v_3
        v.reset(OP_ARM64_MOV_WSTOREIDX4)
        v.add_arg4(ptr, idx, x, mem)
        return true
    }
    loop {
        let ptr = v_0
        let idx = v_1
        if v_2.op != OP_ARM64_MOVW_UREG {
            break
        }
        let x = v_2.args[0]
        let mem = v_3
        v.reset(OP_ARM64_MOV_WSTOREIDX4)
        v.add_arg4(ptr, idx, x, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_msub cmd/compile/internal/ssa.rewriteValueARM64_OpARM64MSUB
function rewrite_value_arm64_op_arm64_msub(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let a = v_0
        let x = v_1
        if v_2.op != OP_ARM64_MOV_DCONST or aux_int_to_int64(v_2.aux_int) != -1 {
            break
        }
        v.reset(OP_ARM64_ADD)
        v.add_arg2(a, x)
        return true
    }
    loop {
        let a = v_0
        if v_2.op != OP_ARM64_MOV_DCONST or aux_int_to_int64(v_2.aux_int) != 0 {
            break
        }
        v.copy_of(a)
        return true
    }
    loop {
        let a = v_0
        let x = v_1
        if v_2.op != OP_ARM64_MOV_DCONST or aux_int_to_int64(v_2.aux_int) != 1 {
            break
        }
        v.reset(OP_ARM64_SUB)
        v.add_arg2(a, x)
        return true
    }
    loop {
        let a = v_0
        let x = v_1
        if v_2.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_2.aux_int)
        if not is_power_of_two(c) {
            break
        }
        v.reset(OP_ARM64_SU_BSHIFT_LL)
        v.aux_int = int64_to_aux_int(log64(c))
        v.add_arg2(a, x)
        return true
    }
    loop {
        let a = v_0
        let x = v_1
        if v_2.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_2.aux_int)
        if not (is_power_of_two(c - 1) and c >= 3) {
            break
        }
        v.reset(OP_ARM64_SUB)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_AD_DSHIFT_LL, x.type)
        v0.aux_int = int64_to_aux_int(log64(c - 1))
        v0.add_arg2(x, x)
        v.add_arg2(a, v0)
        return true
    }
    loop {
        let a = v_0
        let x = v_1
        if v_2.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_2.aux_int)
        if not (is_power_of_two(c + 1) and c >= 7) {
            break
        }
        v.reset(OP_ARM64_ADD)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_SU_BSHIFT_LL, x.type)
        v0.aux_int = int64_to_aux_int(log64(c + 1))
        v0.add_arg2(x, x)
        v.add_arg2(a, v0)
        return true
    }
    loop {
        let a = v_0
        let x = v_1
        if v_2.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_2.aux_int)
        if not (c % 3 == 0 and is_power_of_two(c / 3)) {
            break
        }
        v.reset(OP_ARM64_AD_DSHIFT_LL)
        v.aux_int = int64_to_aux_int(log64(c / 3))
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_SU_BSHIFT_LL, x.type)
        v0.aux_int = int64_to_aux_int(2)
        v0.add_arg2(x, x)
        v.add_arg2(a, v0)
        return true
    }
    loop {
        let a = v_0
        let x = v_1
        if v_2.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_2.aux_int)
        if not (c % 5 == 0 and is_power_of_two(c / 5)) {
            break
        }
        v.reset(OP_ARM64_SU_BSHIFT_LL)
        v.aux_int = int64_to_aux_int(log64(c / 5))
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_AD_DSHIFT_LL, x.type)
        v0.aux_int = int64_to_aux_int(2)
        v0.add_arg2(x, x)
        v.add_arg2(a, v0)
        return true
    }
    loop {
        let a = v_0
        let x = v_1
        if v_2.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_2.aux_int)
        if not (c % 7 == 0 and is_power_of_two(c / 7)) {
            break
        }
        v.reset(OP_ARM64_AD_DSHIFT_LL)
        v.aux_int = int64_to_aux_int(log64(c / 7))
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_SU_BSHIFT_LL, x.type)
        v0.aux_int = int64_to_aux_int(3)
        v0.add_arg2(x, x)
        v.add_arg2(a, v0)
        return true
    }
    loop {
        let a = v_0
        let x = v_1
        if v_2.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_2.aux_int)
        if not (c % 9 == 0 and is_power_of_two(c / 9)) {
            break
        }
        v.reset(OP_ARM64_SU_BSHIFT_LL)
        v.aux_int = int64_to_aux_int(log64(c / 9))
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_AD_DSHIFT_LL, x.type)
        v0.aux_int = int64_to_aux_int(3)
        v0.add_arg2(x, x)
        v.add_arg2(a, v0)
        return true
    }
    loop {
        let a = v_0
        if v_1.op != OP_ARM64_MOV_DCONST or aux_int_to_int64(v_1.aux_int) != -1 {
            break
        }
        let x = v_2
        v.reset(OP_ARM64_ADD)
        v.add_arg2(a, x)
        return true
    }
    loop {
        let a = v_0
        if v_1.op != OP_ARM64_MOV_DCONST or aux_int_to_int64(v_1.aux_int) != 0 {
            break
        }
        v.copy_of(a)
        return true
    }
    loop {
        let a = v_0
        if v_1.op != OP_ARM64_MOV_DCONST or aux_int_to_int64(v_1.aux_int) != 1 {
            break
        }
        let x = v_2
        v.reset(OP_ARM64_SUB)
        v.add_arg2(a, x)
        return true
    }
    loop {
        let a = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        let x = v_2
        if not is_power_of_two(c) {
            break
        }
        v.reset(OP_ARM64_SU_BSHIFT_LL)
        v.aux_int = int64_to_aux_int(log64(c))
        v.add_arg2(a, x)
        return true
    }
    loop {
        let a = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        let x = v_2
        if not (is_power_of_two(c - 1) and c >= 3) {
            break
        }
        v.reset(OP_ARM64_SUB)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_AD_DSHIFT_LL, x.type)
        v0.aux_int = int64_to_aux_int(log64(c - 1))
        v0.add_arg2(x, x)
        v.add_arg2(a, v0)
        return true
    }
    loop {
        let a = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        let x = v_2
        if not (is_power_of_two(c + 1) and c >= 7) {
            break
        }
        v.reset(OP_ARM64_ADD)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_SU_BSHIFT_LL, x.type)
        v0.aux_int = int64_to_aux_int(log64(c + 1))
        v0.add_arg2(x, x)
        v.add_arg2(a, v0)
        return true
    }
    loop {
        let a = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        let x = v_2
        if not (c % 3 == 0 and is_power_of_two(c / 3)) {
            break
        }
        v.reset(OP_ARM64_AD_DSHIFT_LL)
        v.aux_int = int64_to_aux_int(log64(c / 3))
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_SU_BSHIFT_LL, x.type)
        v0.aux_int = int64_to_aux_int(2)
        v0.add_arg2(x, x)
        v.add_arg2(a, v0)
        return true
    }
    loop {
        let a = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        let x = v_2
        if not (c % 5 == 0 and is_power_of_two(c / 5)) {
            break
        }
        v.reset(OP_ARM64_SU_BSHIFT_LL)
        v.aux_int = int64_to_aux_int(log64(c / 5))
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_AD_DSHIFT_LL, x.type)
        v0.aux_int = int64_to_aux_int(2)
        v0.add_arg2(x, x)
        v.add_arg2(a, v0)
        return true
    }
    loop {
        let a = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        let x = v_2
        if not (c % 7 == 0 and is_power_of_two(c / 7)) {
            break
        }
        v.reset(OP_ARM64_AD_DSHIFT_LL)
        v.aux_int = int64_to_aux_int(log64(c / 7))
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_SU_BSHIFT_LL, x.type)
        v0.aux_int = int64_to_aux_int(3)
        v0.add_arg2(x, x)
        v.add_arg2(a, v0)
        return true
    }
    loop {
        let a = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        let x = v_2
        if not (c % 9 == 0 and is_power_of_two(c / 9)) {
            break
        }
        v.reset(OP_ARM64_SU_BSHIFT_LL)
        v.aux_int = int64_to_aux_int(log64(c / 9))
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_AD_DSHIFT_LL, x.type)
        v0.aux_int = int64_to_aux_int(3)
        v0.add_arg2(x, x)
        v.add_arg2(a, v0)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let x = v_1
        let y = v_2
        v.reset(OP_ARM64_AD_DCONST)
        v.aux_int = int64_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_MNEG, x.type)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
    loop {
        let a = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        if v_2.op != OP_ARM64_MOV_DCONST {
            break
        }
        let d = aux_int_to_int64(v_2.aux_int)
        v.reset(OP_ARM64_SU_BCONST)
        v.aux_int = int64_to_aux_int(c * d)
        v.add_arg(a)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_msubw cmd/compile/internal/ssa.rewriteValueARM64_OpARM64MSUBW
function rewrite_value_arm64_op_arm64_msubw(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let a = v_0
        let x = v_1
        if v_2.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_2.aux_int)
        if not (c as int32 == -1) {
            break
        }
        v.reset(OP_ARM64_MOVW_UREG)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_ADD, a.type)
        v0.add_arg2(a, x)
        v.add_arg(v0)
        return true
    }
    loop {
        let a = v_0
        if v_2.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_2.aux_int)
        if not (c as int32 == 0) {
            break
        }
        v.reset(OP_ARM64_MOVW_UREG)
        v.add_arg(a)
        return true
    }
    loop {
        let a = v_0
        let x = v_1
        if v_2.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_2.aux_int)
        if not (c as int32 == 1) {
            break
        }
        v.reset(OP_ARM64_MOVW_UREG)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_SUB, a.type)
        v0.add_arg2(a, x)
        v.add_arg(v0)
        return true
    }
    loop {
        let a = v_0
        let x = v_1
        if v_2.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_2.aux_int)
        if not is_power_of_two(c) {
            break
        }
        v.reset(OP_ARM64_MOVW_UREG)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_SU_BSHIFT_LL, a.type)
        v0.aux_int = int64_to_aux_int(log64(c))
        v0.add_arg2(a, x)
        v.add_arg(v0)
        return true
    }
    loop {
        let a = v_0
        let x = v_1
        if v_2.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_2.aux_int)
        if not (is_power_of_two(c - 1) and c as int32 >= 3) {
            break
        }
        v.reset(OP_ARM64_MOVW_UREG)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_SUB, a.type)
        let mutable v1 = b.new_value0(v.pos, OP_ARM64_AD_DSHIFT_LL, x.type)
        v1.aux_int = int64_to_aux_int(log64(c - 1))
        v1.add_arg2(x, x)
        v0.add_arg2(a, v1)
        v.add_arg(v0)
        return true
    }
    loop {
        let a = v_0
        let x = v_1
        if v_2.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_2.aux_int)
        if not (is_power_of_two(c + 1) and c as int32 >= 7) {
            break
        }
        v.reset(OP_ARM64_MOVW_UREG)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_ADD, a.type)
        let mutable v1 = b.new_value0(v.pos, OP_ARM64_SU_BSHIFT_LL, x.type)
        v1.aux_int = int64_to_aux_int(log64(c + 1))
        v1.add_arg2(x, x)
        v0.add_arg2(a, v1)
        v.add_arg(v0)
        return true
    }
    loop {
        let a = v_0
        let x = v_1
        if v_2.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_2.aux_int)
        if not (c % 3 == 0 and is_power_of_two(c / 3) and is32_bit(c)) {
            break
        }
        v.reset(OP_ARM64_MOVW_UREG)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_AD_DSHIFT_LL, a.type)
        v0.aux_int = int64_to_aux_int(log64(c / 3))
        let mutable v1 = b.new_value0(v.pos, OP_ARM64_SU_BSHIFT_LL, x.type)
        v1.aux_int = int64_to_aux_int(2)
        v1.add_arg2(x, x)
        v0.add_arg2(a, v1)
        v.add_arg(v0)
        return true
    }
    loop {
        let a = v_0
        let x = v_1
        if v_2.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_2.aux_int)
        if not (c % 5 == 0 and is_power_of_two(c / 5) and is32_bit(c)) {
            break
        }
        v.reset(OP_ARM64_MOVW_UREG)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_SU_BSHIFT_LL, a.type)
        v0.aux_int = int64_to_aux_int(log64(c / 5))
        let mutable v1 = b.new_value0(v.pos, OP_ARM64_AD_DSHIFT_LL, x.type)
        v1.aux_int = int64_to_aux_int(2)
        v1.add_arg2(x, x)
        v0.add_arg2(a, v1)
        v.add_arg(v0)
        return true
    }
    loop {
        let a = v_0
        let x = v_1
        if v_2.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_2.aux_int)
        if not (c % 7 == 0 and is_power_of_two(c / 7) and is32_bit(c)) {
            break
        }
        v.reset(OP_ARM64_MOVW_UREG)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_AD_DSHIFT_LL, a.type)
        v0.aux_int = int64_to_aux_int(log64(c / 7))
        let mutable v1 = b.new_value0(v.pos, OP_ARM64_SU_BSHIFT_LL, x.type)
        v1.aux_int = int64_to_aux_int(3)
        v1.add_arg2(x, x)
        v0.add_arg2(a, v1)
        v.add_arg(v0)
        return true
    }
    loop {
        let a = v_0
        let x = v_1
        if v_2.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_2.aux_int)
        if not (c % 9 == 0 and is_power_of_two(c / 9) and is32_bit(c)) {
            break
        }
        v.reset(OP_ARM64_MOVW_UREG)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_SU_BSHIFT_LL, a.type)
        v0.aux_int = int64_to_aux_int(log64(c / 9))
        let mutable v1 = b.new_value0(v.pos, OP_ARM64_AD_DSHIFT_LL, x.type)
        v1.aux_int = int64_to_aux_int(3)
        v1.add_arg2(x, x)
        v0.add_arg2(a, v1)
        v.add_arg(v0)
        return true
    }
    loop {
        let a = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        let x = v_2
        if not (c as int32 == -1) {
            break
        }
        v.reset(OP_ARM64_MOVW_UREG)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_ADD, a.type)
        v0.add_arg2(a, x)
        v.add_arg(v0)
        return true
    }
    loop {
        let a = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        if not (c as int32 == 0) {
            break
        }
        v.reset(OP_ARM64_MOVW_UREG)
        v.add_arg(a)
        return true
    }
    loop {
        let a = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        let x = v_2
        if not (c as int32 == 1) {
            break
        }
        v.reset(OP_ARM64_MOVW_UREG)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_SUB, a.type)
        v0.add_arg2(a, x)
        v.add_arg(v0)
        return true
    }
    loop {
        let a = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        let x = v_2
        if not is_power_of_two(c) {
            break
        }
        v.reset(OP_ARM64_MOVW_UREG)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_SU_BSHIFT_LL, a.type)
        v0.aux_int = int64_to_aux_int(log64(c))
        v0.add_arg2(a, x)
        v.add_arg(v0)
        return true
    }
    loop {
        let a = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        let x = v_2
        if not (is_power_of_two(c - 1) and c as int32 >= 3) {
            break
        }
        v.reset(OP_ARM64_MOVW_UREG)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_SUB, a.type)
        let mutable v1 = b.new_value0(v.pos, OP_ARM64_AD_DSHIFT_LL, x.type)
        v1.aux_int = int64_to_aux_int(log64(c - 1))
        v1.add_arg2(x, x)
        v0.add_arg2(a, v1)
        v.add_arg(v0)
        return true
    }
    loop {
        let a = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        let x = v_2
        if not (is_power_of_two(c + 1) and c as int32 >= 7) {
            break
        }
        v.reset(OP_ARM64_MOVW_UREG)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_ADD, a.type)
        let mutable v1 = b.new_value0(v.pos, OP_ARM64_SU_BSHIFT_LL, x.type)
        v1.aux_int = int64_to_aux_int(log64(c + 1))
        v1.add_arg2(x, x)
        v0.add_arg2(a, v1)
        v.add_arg(v0)
        return true
    }
    loop {
        let a = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        let x = v_2
        if not (c % 3 == 0 and is_power_of_two(c / 3) and is32_bit(c)) {
            break
        }
        v.reset(OP_ARM64_MOVW_UREG)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_AD_DSHIFT_LL, a.type)
        v0.aux_int = int64_to_aux_int(log64(c / 3))
        let mutable v1 = b.new_value0(v.pos, OP_ARM64_SU_BSHIFT_LL, x.type)
        v1.aux_int = int64_to_aux_int(2)
        v1.add_arg2(x, x)
        v0.add_arg2(a, v1)
        v.add_arg(v0)
        return true
    }
    loop {
        let a = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        let x = v_2
        if not (c % 5 == 0 and is_power_of_two(c / 5) and is32_bit(c)) {
            break
        }
        v.reset(OP_ARM64_MOVW_UREG)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_SU_BSHIFT_LL, a.type)
        v0.aux_int = int64_to_aux_int(log64(c / 5))
        let mutable v1 = b.new_value0(v.pos, OP_ARM64_AD_DSHIFT_LL, x.type)
        v1.aux_int = int64_to_aux_int(2)
        v1.add_arg2(x, x)
        v0.add_arg2(a, v1)
        v.add_arg(v0)
        return true
    }
    loop {
        let a = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        let x = v_2
        if not (c % 7 == 0 and is_power_of_two(c / 7) and is32_bit(c)) {
            break
        }
        v.reset(OP_ARM64_MOVW_UREG)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_AD_DSHIFT_LL, a.type)
        v0.aux_int = int64_to_aux_int(log64(c / 7))
        let mutable v1 = b.new_value0(v.pos, OP_ARM64_SU_BSHIFT_LL, x.type)
        v1.aux_int = int64_to_aux_int(3)
        v1.add_arg2(x, x)
        v0.add_arg2(a, v1)
        v.add_arg(v0)
        return true
    }
    loop {
        let a = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        let x = v_2
        if not (c % 9 == 0 and is_power_of_two(c / 9) and is32_bit(c)) {
            break
        }
        v.reset(OP_ARM64_MOVW_UREG)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_SU_BSHIFT_LL, a.type)
        v0.aux_int = int64_to_aux_int(log64(c / 9))
        let mutable v1 = b.new_value0(v.pos, OP_ARM64_AD_DSHIFT_LL, x.type)
        v1.aux_int = int64_to_aux_int(3)
        v1.add_arg2(x, x)
        v0.add_arg2(a, v1)
        v.add_arg(v0)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let x = v_1
        let y = v_2
        v.reset(OP_ARM64_MOVW_UREG)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_AD_DCONST, x.type)
        v0.aux_int = int64_to_aux_int(c)
        let mutable v1 = b.new_value0(v.pos, OP_ARM64_MNEGW, x.type)
        v1.add_arg2(x, y)
        v0.add_arg(v1)
        v.add_arg(v0)
        return true
    }
    loop {
        let a = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        if v_2.op != OP_ARM64_MOV_DCONST {
            break
        }
        let d = aux_int_to_int64(v_2.aux_int)
        v.reset(OP_ARM64_MOVW_UREG)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_SU_BCONST, a.type)
        v0.aux_int = int64_to_aux_int(c * d)
        v0.add_arg(a)
        v.add_arg(v0)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_mul cmd/compile/internal/ssa.rewriteValueARM64_OpARM64MUL
function rewrite_value_arm64_op_arm64_mul(mutable v: &Value) -> boolean {
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    let b = v.block
    let config = b.func.config
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                if v_0.op != OP_ARM64_NEG {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let x = v_0.args[0]
                let y = v_1
                v.reset(OP_ARM64_MNEG)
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
                if v_1.op != OP_ARM64_MOV_DCONST or aux_int_to_int64(v_1.aux_int) != 0 {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_ARM64_MOV_DCONST)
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
                if v_1.op != OP_ARM64_MOV_DCONST or aux_int_to_int64(v_1.aux_int) != 1 {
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
                if v_1.op != OP_ARM64_MOV_DCONST {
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
                if v_0.op != OP_ARM64_MOV_DCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int64(v_0.aux_int)
                if v_1.op != OP_ARM64_MOV_DCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let d = aux_int_to_int64(v_1.aux_int)
                v.reset(OP_ARM64_MOV_DCONST)
                v.aux_int = int64_to_aux_int(c * d)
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
                if r.op != OP_ARM64_MOVW_UREG {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let x = r.args[0]
                let s = v_1
                if s.op != OP_ARM64_MOVW_UREG {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let y = s.args[0]
                if not (r.uses == 1 and s.uses == 1) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_ARM64_UMULL)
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
                if r.op != OP_ARM64_MOV_WREG {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let x = r.args[0]
                let s = v_1
                if s.op != OP_ARM64_MOV_WREG {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let y = s.args[0]
                if not (r.uses == 1 and s.uses == 1) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_ARM64_MULL)
                v.add_arg2(x, y)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_mulw cmd/compile/internal/ssa.rewriteValueARM64_OpARM64MULW
function rewrite_value_arm64_op_arm64_mulw(mutable v: &Value) -> boolean {
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    let b = v.block
    let config = b.func.config
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                if v_0.op != OP_ARM64_NEG {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let x = v_0.args[0]
                let y = v_1
                v.reset(OP_ARM64_MNEGW)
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
                if v_1.op != OP_ARM64_MOV_DCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int64(v_1.aux_int)
                if not (c as int32 == 0) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_ARM64_MOV_DCONST)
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
                if v_1.op != OP_ARM64_MOV_DCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int64(v_1.aux_int)
                if not (c as int32 == 1) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_ARM64_MOVW_UREG)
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
                if v_1.op != OP_ARM64_MOV_DCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int64(v_1.aux_int)
                if not (v.type.size() <= 4 and can_mul_strength_reduce32(config, c as int32)) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.copy_of(mul_strength_reduce32(v, x, c as int32))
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
                if v_0.op != OP_ARM64_MOV_DCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int64(v_0.aux_int)
                if v_1.op != OP_ARM64_MOV_DCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let d = aux_int_to_int64(v_1.aux_int)
                v.reset(OP_ARM64_MOV_DCONST)
                v.aux_int = int64_to_aux_int((c * d) as uint32 as int64)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_mvn cmd/compile/internal/ssa.rewriteValueARM64_OpARM64MVN
function rewrite_value_arm64_op_arm64_mvn(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP_ARM64_XOR {
            break
        }
        let y = v_0.args[1]
        let x = v_0.args[0]
        v.reset(OP_ARM64_EON)
        v.add_arg2(x, y)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        v.reset(OP_ARM64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(~c)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_ARM64_SL_LCONST {
            break
        }
        let c = aux_int_to_int64(x.aux_int)
        let y = x.args[0]
        if not clobber_if_dead(x) {
            break
        }
        v.reset(OP_ARM64_MV_NSHIFT_LL)
        v.aux_int = int64_to_aux_int(c)
        v.add_arg(y)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_ARM64_SR_LCONST {
            break
        }
        let c = aux_int_to_int64(x.aux_int)
        let y = x.args[0]
        if not clobber_if_dead(x) {
            break
        }
        v.reset(OP_ARM64_MV_NSHIFT_RL)
        v.aux_int = int64_to_aux_int(c)
        v.add_arg(y)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_ARM64_SR_ACONST {
            break
        }
        let c = aux_int_to_int64(x.aux_int)
        let y = x.args[0]
        if not clobber_if_dead(x) {
            break
        }
        v.reset(OP_ARM64_MV_NSHIFT_RA)
        v.aux_int = int64_to_aux_int(c)
        v.add_arg(y)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_ARM64_RO_RCONST {
            break
        }
        let c = aux_int_to_int64(x.aux_int)
        let y = x.args[0]
        if not clobber_if_dead(x) {
            break
        }
        v.reset(OP_ARM64_MV_NSHIFT_RO)
        v.aux_int = int64_to_aux_int(c)
        v.add_arg(y)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_mv_nshift_ll cmd/compile/internal/ssa.rewriteValueARM64_OpARM64MVNshiftLL
function rewrite_value_arm64_op_arm64_mv_nshift_ll(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let d = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        v.reset(OP_ARM64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(~(((c as uint64) << (d as uint64)) as int64))
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_mv_nshift_ra cmd/compile/internal/ssa.rewriteValueARM64_OpARM64MVNshiftRA
function rewrite_value_arm64_op_arm64_mv_nshift_ra(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let d = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        v.reset(OP_ARM64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(~(c >> (d as uint64)))
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_mv_nshift_rl cmd/compile/internal/ssa.rewriteValueARM64_OpARM64MVNshiftRL
function rewrite_value_arm64_op_arm64_mv_nshift_rl(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let d = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        v.reset(OP_ARM64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(~(((c as uint64) >> (d as uint64)) as int64))
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_mv_nshift_ro cmd/compile/internal/ssa.rewriteValueARM64_OpARM64MVNshiftRO
function rewrite_value_arm64_op_arm64_mv_nshift_ro(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let d = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        v.reset(OP_ARM64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(~rotate_right64(c, d))
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_neg cmd/compile/internal/ssa.rewriteValueARM64_OpARM64NEG
function rewrite_value_arm64_op_arm64_neg(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP_ARM64_MUL {
            break
        }
        let y = v_0.args[1]
        let x = v_0.args[0]
        v.reset(OP_ARM64_MNEG)
        v.add_arg2(x, y)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_MULW {
            break
        }
        let y = v_0.args[1]
        let x = v_0.args[0]
        if not (v.type.size() <= 4) {
            break
        }
        v.reset(OP_ARM64_MNEGW)
        v.add_arg2(x, y)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_SUB {
            break
        }
        let y = v_0.args[1]
        let x = v_0.args[0]
        v.reset(OP_ARM64_SUB)
        v.add_arg2(y, x)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_NEG {
            break
        }
        let x = v_0.args[0]
        v.copy_of(x)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        v.reset(OP_ARM64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(-c)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_ARM64_SL_LCONST {
            break
        }
        let c = aux_int_to_int64(x.aux_int)
        let y = x.args[0]
        if not clobber_if_dead(x) {
            break
        }
        v.reset(OP_ARM64_NE_GSHIFT_LL)
        v.aux_int = int64_to_aux_int(c)
        v.add_arg(y)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_ARM64_SR_LCONST {
            break
        }
        let c = aux_int_to_int64(x.aux_int)
        let y = x.args[0]
        if not clobber_if_dead(x) {
            break
        }
        v.reset(OP_ARM64_NE_GSHIFT_RL)
        v.aux_int = int64_to_aux_int(c)
        v.add_arg(y)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_ARM64_SR_ACONST {
            break
        }
        let c = aux_int_to_int64(x.aux_int)
        let y = x.args[0]
        if not clobber_if_dead(x) {
            break
        }
        v.reset(OP_ARM64_NE_GSHIFT_RA)
        v.aux_int = int64_to_aux_int(c)
        v.add_arg(y)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_ne_gshift_ll cmd/compile/internal/ssa.rewriteValueARM64_OpARM64NEGshiftLL
function rewrite_value_arm64_op_arm64_ne_gshift_ll(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let d = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        v.reset(OP_ARM64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(-(((c as uint64) << (d as uint64)) as int64))
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_ne_gshift_ra cmd/compile/internal/ssa.rewriteValueARM64_OpARM64NEGshiftRA
function rewrite_value_arm64_op_arm64_ne_gshift_ra(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let d = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        v.reset(OP_ARM64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(-(c >> (d as uint64)))
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_ne_gshift_rl cmd/compile/internal/ssa.rewriteValueARM64_OpARM64NEGshiftRL
function rewrite_value_arm64_op_arm64_ne_gshift_rl(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let d = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        v.reset(OP_ARM64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(-(((c as uint64) >> (d as uint64)) as int64))
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_not_equal cmd/compile/internal/ssa.rewriteValueARM64_OpARM64NotEqual
function rewrite_value_arm64_op_arm64_not_equal(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        if v_0.op != OP_ARM64_CM_PCONST or aux_int_to_int64(v_0.aux_int) != 0 {
            break
        }
        let z = v_0.args[0]
        if z.op != OP_ARM64_AND {
            break
        }
        let y = z.args[1]
        let x = z.args[0]
        if not (z.uses == 1) {
            break
        }
        v.reset(OP_ARM64_NOT_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_TST, types::type_flags)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_CMP_WCONST or aux_int_to_int32(v_0.aux_int) != 0 {
            break
        }
        let x = v_0.args[0]
        if x.op != OP_ARM64_AN_DCONST {
            break
        }
        let c = aux_int_to_int64(x.aux_int)
        let y = x.args[0]
        if not (x.uses == 1) {
            break
        }
        v.reset(OP_ARM64_NOT_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_TST_WCONST, types::type_flags)
        v0.aux_int = int32_to_aux_int(c as int32)
        v0.add_arg(y)
        v.add_arg(v0)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_CMP_WCONST or aux_int_to_int32(v_0.aux_int) != 0 {
            break
        }
        let z = v_0.args[0]
        if z.op != OP_ARM64_AND {
            break
        }
        let y = z.args[1]
        let x = z.args[0]
        if not (z.uses == 1) {
            break
        }
        v.reset(OP_ARM64_NOT_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_TSTW, types::type_flags)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_CM_PCONST or aux_int_to_int64(v_0.aux_int) != 0 {
            break
        }
        let x = v_0.args[0]
        if x.op != OP_ARM64_AN_DCONST {
            break
        }
        let c = aux_int_to_int64(x.aux_int)
        let y = x.args[0]
        if not (x.uses == 1) {
            break
        }
        v.reset(OP_ARM64_NOT_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_TS_TCONST, types::type_flags)
        v0.aux_int = int64_to_aux_int(c)
        v0.add_arg(y)
        v.add_arg(v0)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_CMP {
            break
        }
        _ = v_0.args[1]
        let x = v_0.args[0]
        let z = v_0.args[1]
        if z.op != OP_ARM64_NEG {
            break
        }
        let y = z.args[0]
        if not (z.uses == 1) {
            break
        }
        v.reset(OP_ARM64_NOT_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_CMN, types::type_flags)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_CMPW {
            break
        }
        _ = v_0.args[1]
        let x = v_0.args[0]
        let z = v_0.args[1]
        if z.op != OP_ARM64_NEG {
            break
        }
        let y = z.args[0]
        if not (z.uses == 1) {
            break
        }
        v.reset(OP_ARM64_NOT_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_CMNW, types::type_flags)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_CM_PCONST or aux_int_to_int64(v_0.aux_int) != 0 {
            break
        }
        let x = v_0.args[0]
        if x.op != OP_ARM64_AD_DCONST {
            break
        }
        let c = aux_int_to_int64(x.aux_int)
        let y = x.args[0]
        if not (x.uses == 1) {
            break
        }
        v.reset(OP_ARM64_NOT_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_CM_NCONST, types::type_flags)
        v0.aux_int = int64_to_aux_int(c)
        v0.add_arg(y)
        v.add_arg(v0)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_CMP_WCONST or aux_int_to_int32(v_0.aux_int) != 0 {
            break
        }
        let x = v_0.args[0]
        if x.op != OP_ARM64_AD_DCONST {
            break
        }
        let c = aux_int_to_int64(x.aux_int)
        let y = x.args[0]
        if not (x.uses == 1) {
            break
        }
        v.reset(OP_ARM64_NOT_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_CMN_WCONST, types::type_flags)
        v0.aux_int = int32_to_aux_int(c as int32)
        v0.add_arg(y)
        v.add_arg(v0)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_CM_PCONST or aux_int_to_int64(v_0.aux_int) != 0 {
            break
        }
        let z = v_0.args[0]
        if z.op != OP_ARM64_ADD {
            break
        }
        let y = z.args[1]
        let x = z.args[0]
        if not (z.uses == 1) {
            break
        }
        v.reset(OP_ARM64_NOT_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_CMN, types::type_flags)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_CMP_WCONST or aux_int_to_int32(v_0.aux_int) != 0 {
            break
        }
        let z = v_0.args[0]
        if z.op != OP_ARM64_ADD {
            break
        }
        let y = z.args[1]
        let x = z.args[0]
        if not (z.uses == 1) {
            break
        }
        v.reset(OP_ARM64_NOT_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_CMNW, types::type_flags)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_CM_PCONST or aux_int_to_int64(v_0.aux_int) != 0 {
            break
        }
        let z = v_0.args[0]
        if z.op != OP_ARM64_MADD {
            break
        }
        let y = z.args[2]
        let a = z.args[0]
        let x = z.args[1]
        if not (z.uses == 1) {
            break
        }
        v.reset(OP_ARM64_NOT_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_CMN, types::type_flags)
        let mutable v1 = b.new_value0(v.pos, OP_ARM64_MUL, x.type)
        v1.add_arg2(x, y)
        v0.add_arg2(a, v1)
        v.add_arg(v0)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_CM_PCONST or aux_int_to_int64(v_0.aux_int) != 0 {
            break
        }
        let z = v_0.args[0]
        if z.op != OP_ARM64_MSUB {
            break
        }
        let y = z.args[2]
        let a = z.args[0]
        let x = z.args[1]
        if not (z.uses == 1) {
            break
        }
        v.reset(OP_ARM64_NOT_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_CMP, types::type_flags)
        let mutable v1 = b.new_value0(v.pos, OP_ARM64_MUL, x.type)
        v1.add_arg2(x, y)
        v0.add_arg2(a, v1)
        v.add_arg(v0)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_CMP_WCONST or aux_int_to_int32(v_0.aux_int) != 0 {
            break
        }
        let z = v_0.args[0]
        if z.op != OP_ARM64_MADDW {
            break
        }
        let y = z.args[2]
        let a = z.args[0]
        let x = z.args[1]
        if not (z.uses == 1) {
            break
        }
        v.reset(OP_ARM64_NOT_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_CMNW, types::type_flags)
        let mutable v1 = b.new_value0(v.pos, OP_ARM64_MULW, x.type)
        v1.add_arg2(x, y)
        v0.add_arg2(a, v1)
        v.add_arg(v0)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_CMP_WCONST or aux_int_to_int32(v_0.aux_int) != 0 {
            break
        }
        let z = v_0.args[0]
        if z.op != OP_ARM64_MSUBW {
            break
        }
        let y = z.args[2]
        let a = z.args[0]
        let x = z.args[1]
        if not (z.uses == 1) {
            break
        }
        v.reset(OP_ARM64_NOT_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_CMPW, types::type_flags)
        let mutable v1 = b.new_value0(v.pos, OP_ARM64_MULW, x.type)
        v1.add_arg2(x, y)
        v0.add_arg2(a, v1)
        v.add_arg(v0)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_FLAG_CONSTANT {
            break
        }
        let fc = aux_int_to_flag_constant(v_0.aux_int)
        v.reset(OP_ARM64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(b2i(fc.ne()))
        return true
    }
    loop {
        if v_0.op != OP_ARM64_INVERT_FLAGS {
            break
        }
        let x = v_0.args[0]
        v.reset(OP_ARM64_NOT_EQUAL)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_or cmd/compile/internal/ssa.rewriteValueARM64_OpARM64OR
function rewrite_value_arm64_op_arm64_or(mutable v: &Value) -> boolean {
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                if v_1.op != OP_ARM64_MOV_DCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int64(v_1.aux_int)
                v.reset(OP_ARM64_O_RCONST)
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
                if v_1.op != OP_ARM64_MVN {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let y = v_1.args[0]
                v.reset(OP_ARM64_ORN)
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
                let x0 = v_0
                let x1 = v_1
                if x1.op != OP_ARM64_SL_LCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int64(x1.aux_int)
                let y = x1.args[0]
                if not clobber_if_dead(x1) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_ARM64_O_RSHIFT_LL)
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
                let x0 = v_0
                let x1 = v_1
                if x1.op != OP_ARM64_SR_LCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int64(x1.aux_int)
                let y = x1.args[0]
                if not clobber_if_dead(x1) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_ARM64_O_RSHIFT_RL)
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
                let x0 = v_0
                let x1 = v_1
                if x1.op != OP_ARM64_SR_ACONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int64(x1.aux_int)
                let y = x1.args[0]
                if not clobber_if_dead(x1) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_ARM64_O_RSHIFT_RA)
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
                let x0 = v_0
                let x1 = v_1
                if x1.op != OP_ARM64_RO_RCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int64(x1.aux_int)
                let y = x1.args[0]
                if not clobber_if_dead(x1) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_ARM64_O_RSHIFT_RO)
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
                if v_0.op != OP_ARM64_UBFIZ {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let bfc = aux_int_to_arm64_bit_field(v_0.aux_int)
                let x = v_0.args[0]
                if v_1.op != OP_ARM64_AN_DCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let ac = aux_int_to_int64(v_1.aux_int)
                let y = v_1.args[0]
                if not (ac == ~(((1 << (bfc.width() as uint)) - 1) << (bfc.lsb() as uint))) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_ARM64_BFI)
                v.aux_int = arm64_bit_field_to_aux_int(bfc)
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
                if v_0.op != OP_ARM64_UBFX {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let bfc = aux_int_to_arm64_bit_field(v_0.aux_int)
                let x = v_0.args[0]
                if v_1.op != OP_ARM64_AN_DCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let ac = aux_int_to_int64(v_1.aux_int)
                let y = v_1.args[0]
                if not (ac == ~((1 << (bfc.width() as uint)) - 1)) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_ARM64_BFXIL)
                v.aux_int = arm64_bit_field_to_aux_int(bfc)
                v.add_arg2(y, x)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_orn cmd/compile/internal/ssa.rewriteValueARM64_OpARM64ORN
function rewrite_value_arm64_op_arm64_orn(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        v.reset(OP_ARM64_O_RCONST)
        v.aux_int = int64_to_aux_int(~c)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x != v_1 {
            break
        }
        v.reset(OP_ARM64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(-1)
        return true
    }
    loop {
        let x0 = v_0
        let x1 = v_1
        if x1.op != OP_ARM64_SL_LCONST {
            break
        }
        let c = aux_int_to_int64(x1.aux_int)
        let y = x1.args[0]
        if not clobber_if_dead(x1) {
            break
        }
        v.reset(OP_ARM64_OR_NSHIFT_LL)
        v.aux_int = int64_to_aux_int(c)
        v.add_arg2(x0, y)
        return true
    }
    loop {
        let x0 = v_0
        let x1 = v_1
        if x1.op != OP_ARM64_SR_LCONST {
            break
        }
        let c = aux_int_to_int64(x1.aux_int)
        let y = x1.args[0]
        if not clobber_if_dead(x1) {
            break
        }
        v.reset(OP_ARM64_OR_NSHIFT_RL)
        v.aux_int = int64_to_aux_int(c)
        v.add_arg2(x0, y)
        return true
    }
    loop {
        let x0 = v_0
        let x1 = v_1
        if x1.op != OP_ARM64_SR_ACONST {
            break
        }
        let c = aux_int_to_int64(x1.aux_int)
        let y = x1.args[0]
        if not clobber_if_dead(x1) {
            break
        }
        v.reset(OP_ARM64_OR_NSHIFT_RA)
        v.aux_int = int64_to_aux_int(c)
        v.add_arg2(x0, y)
        return true
    }
    loop {
        let x0 = v_0
        let x1 = v_1
        if x1.op != OP_ARM64_RO_RCONST {
            break
        }
        let c = aux_int_to_int64(x1.aux_int)
        let y = x1.args[0]
        if not clobber_if_dead(x1) {
            break
        }
        v.reset(OP_ARM64_OR_NSHIFT_RO)
        v.aux_int = int64_to_aux_int(c)
        v.add_arg2(x0, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_or_nshift_ll cmd/compile/internal/ssa.rewriteValueARM64_OpARM64ORNshiftLL
function rewrite_value_arm64_op_arm64_or_nshift_ll(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let d = aux_int_to_int64(v.aux_int)
        let x = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        v.reset(OP_ARM64_O_RCONST)
        v.aux_int = int64_to_aux_int(~(((c as uint64) << (d as uint64)) as int64))
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_SL_LCONST or aux_int_to_int64(v_0.aux_int) != c {
            break
        }
        let x = v_0.args[0]
        if x != v_1 {
            break
        }
        v.reset(OP_ARM64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(-1)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_or_nshift_ra cmd/compile/internal/ssa.rewriteValueARM64_OpARM64ORNshiftRA
function rewrite_value_arm64_op_arm64_or_nshift_ra(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let d = aux_int_to_int64(v.aux_int)
        let x = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        v.reset(OP_ARM64_O_RCONST)
        v.aux_int = int64_to_aux_int(~(c >> (d as uint64)))
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_SR_ACONST or aux_int_to_int64(v_0.aux_int) != c {
            break
        }
        let x = v_0.args[0]
        if x != v_1 {
            break
        }
        v.reset(OP_ARM64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(-1)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_or_nshift_rl cmd/compile/internal/ssa.rewriteValueARM64_OpARM64ORNshiftRL
function rewrite_value_arm64_op_arm64_or_nshift_rl(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let d = aux_int_to_int64(v.aux_int)
        let x = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        v.reset(OP_ARM64_O_RCONST)
        v.aux_int = int64_to_aux_int(~(((c as uint64) >> (d as uint64)) as int64))
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_SR_LCONST or aux_int_to_int64(v_0.aux_int) != c {
            break
        }
        let x = v_0.args[0]
        if x != v_1 {
            break
        }
        v.reset(OP_ARM64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(-1)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_or_nshift_ro cmd/compile/internal/ssa.rewriteValueARM64_OpARM64ORNshiftRO
function rewrite_value_arm64_op_arm64_or_nshift_ro(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let d = aux_int_to_int64(v.aux_int)
        let x = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        v.reset(OP_ARM64_O_RCONST)
        v.aux_int = int64_to_aux_int(~rotate_right64(c, d))
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_RO_RCONST or aux_int_to_int64(v_0.aux_int) != c {
            break
        }
        let x = v_0.args[0]
        if x != v_1 {
            break
        }
        v.reset(OP_ARM64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(-1)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_o_rconst cmd/compile/internal/ssa.rewriteValueARM64_OpARM64ORconst
function rewrite_value_arm64_op_arm64_o_rconst(mutable v: &Value) -> boolean {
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
        v.reset(OP_ARM64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(-1)
        return true
    }
    loop {
        let c = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_MOV_DCONST {
            break
        }
        let d = aux_int_to_int64(v_0.aux_int)
        v.reset(OP_ARM64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(c | d)
        return true
    }
    loop {
        let c = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_O_RCONST {
            break
        }
        let d = aux_int_to_int64(v_0.aux_int)
        let x = v_0.args[0]
        v.reset(OP_ARM64_O_RCONST)
        v.aux_int = int64_to_aux_int(c | d)
        v.add_arg(x)
        return true
    }
    loop {
        let c1 = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_AN_DCONST {
            break
        }
        let c2 = aux_int_to_int64(v_0.aux_int)
        let x = v_0.args[0]
        if not (c2 | c1 == ~0) {
            break
        }
        v.reset(OP_ARM64_O_RCONST)
        v.aux_int = int64_to_aux_int(c1)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_o_rshift_ll cmd/compile/internal/ssa.rewriteValueARM64_OpARM64ORshiftLL
function rewrite_value_arm64_op_arm64_o_rshift_ll(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let d = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let x = v_1
        v.reset(OP_ARM64_O_RCONST)
        v.aux_int = int64_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_SL_LCONST, x.type)
        v0.aux_int = int64_to_aux_int(d)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    loop {
        let d = aux_int_to_int64(v.aux_int)
        let x = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        v.reset(OP_ARM64_O_RCONST)
        v.aux_int = int64_to_aux_int(((c as uint64) << (d as uint64)) as int64)
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_int64(v.aux_int)
        let y = v_0
        if y.op != OP_ARM64_SL_LCONST or aux_int_to_int64(y.aux_int) != c {
            break
        }
        let x = y.args[0]
        if x != v_1 {
            break
        }
        v.copy_of(y)
        return true
    }
    loop {
        if v.type != typ.u_int16 or aux_int_to_int64(v.aux_int) != 8 or v_0.op != OP_ARM64_UBFX or v_0.type != typ.u_int16 or aux_int_to_arm64_bit_field(v_0.aux_int) != arm_bf_aux_int(8, 8) {
            break
        }
        let x = v_0.args[0]
        if x != v_1 {
            break
        }
        v.reset(OP_ARM64_REV16_W)
        v.add_arg(x)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 8 or v_0.op != OP_ARM64_UBFX or aux_int_to_arm64_bit_field(v_0.aux_int) != arm_bf_aux_int(8, 24) {
            break
        }
        let v_0_0 = v_0.args[0]
        if v_0_0.op != OP_ARM64_AN_DCONST {
            break
        }
        let c1 = aux_int_to_int64(v_0_0.aux_int)
        let x = v_0_0.args[0]
        if v_1.op != OP_ARM64_AN_DCONST {
            break
        }
        let c2 = aux_int_to_int64(v_1.aux_int)
        if x != v_1.args[0] or not (c1 as uint32 == 0xff00ff00 and c2 as uint32 == 0x00ff00ff) {
            break
        }
        v.reset(OP_ARM64_REV16_W)
        v.add_arg(x)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 8 or v_0.op != OP_ARM64_SR_LCONST or aux_int_to_int64(v_0.aux_int) != 8 {
            break
        }
        let v_0_0 = v_0.args[0]
        if v_0_0.op != OP_ARM64_AN_DCONST {
            break
        }
        let c1 = aux_int_to_int64(v_0_0.aux_int)
        let x = v_0_0.args[0]
        if v_1.op != OP_ARM64_AN_DCONST {
            break
        }
        let c2 = aux_int_to_int64(v_1.aux_int)
        if x != v_1.args[0] or not (c1 as uint64 == 0xff00ff00ff00ff00 and c2 as uint64 == 0x00ff00ff00ff00ff) {
            break
        }
        v.reset(OP_ARM64_REV16)
        v.add_arg(x)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 8 or v_0.op != OP_ARM64_SR_LCONST or aux_int_to_int64(v_0.aux_int) != 8 {
            break
        }
        let v_0_0 = v_0.args[0]
        if v_0_0.op != OP_ARM64_AN_DCONST {
            break
        }
        let c1 = aux_int_to_int64(v_0_0.aux_int)
        let x = v_0_0.args[0]
        if v_1.op != OP_ARM64_AN_DCONST {
            break
        }
        let c2 = aux_int_to_int64(v_1.aux_int)
        if x != v_1.args[0] or not (c1 as uint64 == 0xff00ff00 and c2 as uint64 == 0x00ff00ff) {
            break
        }
        v.reset(OP_ARM64_REV16)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_AN_DCONST, x.type)
        v0.aux_int = int64_to_aux_int(0xffffffff)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    loop {
        let c = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_SR_LCONST or aux_int_to_int64(v_0.aux_int) != 64 - c {
            break
        }
        let x = v_0.args[0]
        let x2 = v_1
        v.reset(OP_ARM64_EXT_RCONST)
        v.aux_int = int64_to_aux_int(64 - c)
        v.add_arg2(x2, x)
        return true
    }
    loop {
        let mutable t = v.type
        let c = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_UBFX {
            break
        }
        let bfc = aux_int_to_arm64_bit_field(v_0.aux_int)
        let x = v_0.args[0]
        let x2 = v_1
        if not (c < 32 and t.size() == 4 and bfc == arm_bf_aux_int(32 - c, c)) {
            break
        }
        v.reset(OP_ARM64_EXTR_WCONST)
        v.aux_int = int64_to_aux_int(32 - c)
        v.add_arg2(x2, x)
        return true
    }
    loop {
        let s = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_AN_DCONST {
            break
        }
        let xc = aux_int_to_int64(v_0.aux_int)
        let x = v_0.args[0]
        if v_1.op != OP_ARM64_AN_DCONST {
            break
        }
        let yc = aux_int_to_int64(v_1.aux_int)
        let y = v_1.args[0]
        if not (xc == ~(yc << s) and yc & (yc + 1) == 0 and yc > 0 and s + log64(yc + 1) <= 64) {
            break
        }
        v.reset(OP_ARM64_BFI)
        v.aux_int = arm64_bit_field_to_aux_int(arm_bf_aux_int(s, log64(yc + 1)))
        v.add_arg2(x, y)
        return true
    }
    loop {
        let sc = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_UBFX {
            break
        }
        let bfc = aux_int_to_arm64_bit_field(v_0.aux_int)
        let x = v_0.args[0]
        if v_1.op != OP_ARM64_SR_LCONST or aux_int_to_int64(v_1.aux_int) != sc {
            break
        }
        let y = v_1.args[0]
        if not (sc == bfc.width()) {
            break
        }
        v.reset(OP_ARM64_BFXIL)
        v.aux_int = arm64_bit_field_to_aux_int(bfc)
        v.add_arg2(y, x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_o_rshift_ra cmd/compile/internal/ssa.rewriteValueARM64_OpARM64ORshiftRA
function rewrite_value_arm64_op_arm64_o_rshift_ra(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let d = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let x = v_1
        v.reset(OP_ARM64_O_RCONST)
        v.aux_int = int64_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_SR_ACONST, x.type)
        v0.aux_int = int64_to_aux_int(d)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    loop {
        let d = aux_int_to_int64(v.aux_int)
        let x = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        v.reset(OP_ARM64_O_RCONST)
        v.aux_int = int64_to_aux_int(c >> (d as uint64))
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_int64(v.aux_int)
        let y = v_0
        if y.op != OP_ARM64_SR_ACONST or aux_int_to_int64(y.aux_int) != c {
            break
        }
        let x = y.args[0]
        if x != v_1 {
            break
        }
        v.copy_of(y)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_o_rshift_rl cmd/compile/internal/ssa.rewriteValueARM64_OpARM64ORshiftRL
function rewrite_value_arm64_op_arm64_o_rshift_rl(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let d = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let x = v_1
        v.reset(OP_ARM64_O_RCONST)
        v.aux_int = int64_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_SR_LCONST, x.type)
        v0.aux_int = int64_to_aux_int(d)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    loop {
        let d = aux_int_to_int64(v.aux_int)
        let x = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        v.reset(OP_ARM64_O_RCONST)
        v.aux_int = int64_to_aux_int(((c as uint64) >> (d as uint64)) as int64)
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_int64(v.aux_int)
        let y = v_0
        if y.op != OP_ARM64_SR_LCONST or aux_int_to_int64(y.aux_int) != c {
            break
        }
        let x = y.args[0]
        if x != v_1 {
            break
        }
        v.copy_of(y)
        return true
    }
    loop {
        let rc = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_AN_DCONST {
            break
        }
        let ac = aux_int_to_int64(v_0.aux_int)
        let x = v_0.args[0]
        if v_1.op != OP_ARM64_SL_LCONST {
            break
        }
        let lc = aux_int_to_int64(v_1.aux_int)
        let y = v_1.args[0]
        if not (lc > rc and ac == ~(((1 << ((64 - lc) as uint)) - 1) << ((lc - rc) as uint64))) {
            break
        }
        v.reset(OP_ARM64_BFI)
        v.aux_int = arm64_bit_field_to_aux_int(arm_bf_aux_int(lc - rc, 64 - lc))
        v.add_arg2(x, y)
        return true
    }
    loop {
        let rc = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_AN_DCONST {
            break
        }
        let ac = aux_int_to_int64(v_0.aux_int)
        let y = v_0.args[0]
        if v_1.op != OP_ARM64_SL_LCONST {
            break
        }
        let lc = aux_int_to_int64(v_1.aux_int)
        let x = v_1.args[0]
        if not (lc < rc and ac == ~((1 << ((64 - rc) as uint)) - 1)) {
            break
        }
        v.reset(OP_ARM64_BFXIL)
        v.aux_int = arm64_bit_field_to_aux_int(arm_bf_aux_int(rc - lc, 64 - rc))
        v.add_arg2(y, x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_o_rshift_ro cmd/compile/internal/ssa.rewriteValueARM64_OpARM64ORshiftRO
function rewrite_value_arm64_op_arm64_o_rshift_ro(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let d = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let x = v_1
        v.reset(OP_ARM64_O_RCONST)
        v.aux_int = int64_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_RO_RCONST, x.type)
        v0.aux_int = int64_to_aux_int(d)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    loop {
        let d = aux_int_to_int64(v.aux_int)
        let x = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        v.reset(OP_ARM64_O_RCONST)
        v.aux_int = int64_to_aux_int(rotate_right64(c, d))
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_int64(v.aux_int)
        let y = v_0
        if y.op != OP_ARM64_RO_RCONST or aux_int_to_int64(y.aux_int) != c {
            break
        }
        let x = y.args[0]
        if x != v_1 {
            break
        }
        v.copy_of(y)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_rev cmd/compile/internal/ssa.rewriteValueARM64_OpARM64REV
function rewrite_value_arm64_op_arm64_rev(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP_ARM64_REV {
            break
        }
        let p = v_0.args[0]
        v.copy_of(p)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_rev16 cmd/compile/internal/ssa.rewriteValueARM64_OpARM64REV16
function rewrite_value_arm64_op_arm64_rev16(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP_ARM64_MOVW_UREG {
            break
        }
        let x = v_0.args[0]
        v.reset(OP_ARM64_REV16_W)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_revw cmd/compile/internal/ssa.rewriteValueARM64_OpARM64REVW
function rewrite_value_arm64_op_arm64_revw(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP_ARM64_REVW {
            break
        }
        let p = v_0.args[0]
        v.copy_of(p)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_ror cmd/compile/internal/ssa.rewriteValueARM64_OpARM64ROR
function rewrite_value_arm64_op_arm64_ror(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        v.reset(OP_ARM64_RO_RCONST)
        v.aux_int = int64_to_aux_int(c & 63)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_rorw cmd/compile/internal/ssa.rewriteValueARM64_OpARM64RORW
function rewrite_value_arm64_op_arm64_rorw(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        v.reset(OP_ARM64_ROR_WCONST)
        v.aux_int = int64_to_aux_int(c & 31)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_sbc_sflags cmd/compile/internal/ssa.rewriteValueARM64_OpARM64SBCSflags
function rewrite_value_arm64_op_arm64_sbc_sflags(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        if v_2.op != OP_SELECT1 or v_2.type != types::type_flags {
            break
        }
        let v_2_0 = v_2.args[0]
        if v_2_0.op != OP_ARM64_NEG_SFLAGS {
            break
        }
        let v_2_0_0 = v_2_0.args[0]
        if v_2_0_0.op != OP_ARM64_NEG or v_2_0_0.type != typ.u_int64 {
            break
        }
        let v_2_0_0_0 = v_2_0_0.args[0]
        if v_2_0_0_0.op != OP_ARM64_NG_CZEROCARRY or v_2_0_0_0.type != typ.u_int64 {
            break
        }
        let bo = v_2_0_0_0.args[0]
        v.reset(OP_ARM64_SBC_SFLAGS)
        v.add_arg3(x, y, bo)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if v_2.op != OP_SELECT1 or v_2.type != types::type_flags {
            break
        }
        let v_2_0 = v_2.args[0]
        if v_2_0.op != OP_ARM64_NEG_SFLAGS {
            break
        }
        let v_2_0_0 = v_2_0.args[0]
        if v_2_0_0.op != OP_ARM64_MOV_DCONST or aux_int_to_int64(v_2_0_0.aux_int) != 0 {
            break
        }
        v.reset(OP_ARM64_SUB_SFLAGS)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_sbfx cmd/compile/internal/ssa.rewriteValueARM64_OpARM64SBFX
function rewrite_value_arm64_op_arm64_sbfx(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let bfc = aux_int_to_arm64_bit_field(v.aux_int)
        let s = v_0
        if s.op != OP_ARM64_SL_LCONST {
            break
        }
        let sc = aux_int_to_int64(s.aux_int)
        let x = s.args[0]
        if not (s.uses == 1 and sc <= bfc.lsb()) {
            break
        }
        v.reset(OP_ARM64_SBFX)
        v.aux_int = arm64_bit_field_to_aux_int(arm_bf_aux_int(bfc.lsb() - sc, bfc.width()))
        v.add_arg(x)
        return true
    }
    loop {
        let bfc = aux_int_to_arm64_bit_field(v.aux_int)
        let s = v_0
        if s.op != OP_ARM64_SL_LCONST {
            break
        }
        let sc = aux_int_to_int64(s.aux_int)
        let x = s.args[0]
        if not (s.uses == 1 and sc > bfc.lsb() and sc < bfc.lsb() + bfc.width()) {
            break
        }
        v.reset(OP_ARM64_SBFIZ)
        v.aux_int = arm64_bit_field_to_aux_int(arm_bf_aux_int(sc - bfc.lsb(), bfc.width() - (sc - bfc.lsb())))
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_sll cmd/compile/internal/ssa.rewriteValueARM64_OpARM64SLL
function rewrite_value_arm64_op_arm64_sll(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        v.reset(OP_ARM64_SL_LCONST)
        v.aux_int = int64_to_aux_int(c & 63)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_ARM64_AN_DCONST or aux_int_to_int64(v_1.aux_int) != 63 {
            break
        }
        let y = v_1.args[0]
        v.reset(OP_ARM64_SLL)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_sl_lconst cmd/compile/internal/ssa.rewriteValueARM64_OpARM64SLLconst
function rewrite_value_arm64_op_arm64_sl_lconst(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let c = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_MOV_DCONST {
            break
        }
        let d = aux_int_to_int64(v_0.aux_int)
        v.reset(OP_ARM64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(d << (c as uint64))
        return true
    }
    loop {
        let c = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_SR_LCONST or aux_int_to_int64(v_0.aux_int) != c {
            break
        }
        let x = v_0.args[0]
        if not (0 < c and c < 64) {
            break
        }
        v.reset(OP_ARM64_AN_DCONST)
        v.aux_int = int64_to_aux_int(~((1 << (c as uint)) - 1))
        v.add_arg(x)
        return true
    }
    loop {
        let lc = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_MOV_WREG {
            break
        }
        let x = v_0.args[0]
        v.reset(OP_ARM64_SBFIZ)
        v.aux_int = arm64_bit_field_to_aux_int(arm_bf_aux_int(lc, min(32, 64 - lc)))
        v.add_arg(x)
        return true
    }
    loop {
        let lc = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_MOV_HREG {
            break
        }
        let x = v_0.args[0]
        v.reset(OP_ARM64_SBFIZ)
        v.aux_int = arm64_bit_field_to_aux_int(arm_bf_aux_int(lc, min(16, 64 - lc)))
        v.add_arg(x)
        return true
    }
    loop {
        let lc = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_MOV_BREG {
            break
        }
        let x = v_0.args[0]
        v.reset(OP_ARM64_SBFIZ)
        v.aux_int = arm64_bit_field_to_aux_int(arm_bf_aux_int(lc, min(8, 64 - lc)))
        v.add_arg(x)
        return true
    }
    loop {
        let lc = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_MOVW_UREG {
            break
        }
        let x = v_0.args[0]
        v.reset(OP_ARM64_UBFIZ)
        v.aux_int = arm64_bit_field_to_aux_int(arm_bf_aux_int(lc, min(32, 64 - lc)))
        v.add_arg(x)
        return true
    }
    loop {
        let lc = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_MOVH_UREG {
            break
        }
        let x = v_0.args[0]
        v.reset(OP_ARM64_UBFIZ)
        v.aux_int = arm64_bit_field_to_aux_int(arm_bf_aux_int(lc, min(16, 64 - lc)))
        v.add_arg(x)
        return true
    }
    loop {
        let lc = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_MOVB_UREG {
            break
        }
        let x = v_0.args[0]
        v.reset(OP_ARM64_UBFIZ)
        v.aux_int = arm64_bit_field_to_aux_int(arm_bf_aux_int(lc, min(8, 64 - lc)))
        v.add_arg(x)
        return true
    }
    loop {
        let sc = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_AN_DCONST {
            break
        }
        let ac = aux_int_to_int64(v_0.aux_int)
        let x = v_0.args[0]
        if not is_arm64_bf_mask(sc, ac, 0) {
            break
        }
        v.reset(OP_ARM64_UBFIZ)
        v.aux_int = arm64_bit_field_to_aux_int(arm_bf_aux_int(sc, arm64_bf_width(ac, 0)))
        v.add_arg(x)
        return true
    }
    loop {
        let sc = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_UBFIZ {
            break
        }
        let bfc = aux_int_to_arm64_bit_field(v_0.aux_int)
        let x = v_0.args[0]
        if not (sc + bfc.width() + bfc.lsb() < 64) {
            break
        }
        v.reset(OP_ARM64_UBFIZ)
        v.aux_int = arm64_bit_field_to_aux_int(arm_bf_aux_int(bfc.lsb() + sc, bfc.width()))
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_sra cmd/compile/internal/ssa.rewriteValueARM64_OpARM64SRA
function rewrite_value_arm64_op_arm64_sra(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        v.reset(OP_ARM64_SR_ACONST)
        v.aux_int = int64_to_aux_int(c & 63)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_ARM64_AN_DCONST or aux_int_to_int64(v_1.aux_int) != 63 {
            break
        }
        let y = v_1.args[0]
        v.reset(OP_ARM64_SRA)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_sr_aconst cmd/compile/internal/ssa.rewriteValueARM64_OpARM64SRAconst
function rewrite_value_arm64_op_arm64_sr_aconst(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let c = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_MOV_DCONST {
            break
        }
        let d = aux_int_to_int64(v_0.aux_int)
        v.reset(OP_ARM64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(d >> (c as uint64))
        return true
    }
    loop {
        let rc = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_SL_LCONST {
            break
        }
        let lc = aux_int_to_int64(v_0.aux_int)
        let x = v_0.args[0]
        if not (lc > rc) {
            break
        }
        v.reset(OP_ARM64_SBFIZ)
        v.aux_int = arm64_bit_field_to_aux_int(arm_bf_aux_int(lc - rc, 64 - lc))
        v.add_arg(x)
        return true
    }
    loop {
        let rc = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_SL_LCONST {
            break
        }
        let lc = aux_int_to_int64(v_0.aux_int)
        let x = v_0.args[0]
        if not (lc <= rc) {
            break
        }
        v.reset(OP_ARM64_SBFX)
        v.aux_int = arm64_bit_field_to_aux_int(arm_bf_aux_int(rc - lc, 64 - rc))
        v.add_arg(x)
        return true
    }
    loop {
        let rc = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_MOV_WREG {
            break
        }
        let x = v_0.args[0]
        if not (rc < 32) {
            break
        }
        v.reset(OP_ARM64_SBFX)
        v.aux_int = arm64_bit_field_to_aux_int(arm_bf_aux_int(rc, 32 - rc))
        v.add_arg(x)
        return true
    }
    loop {
        let rc = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_MOV_HREG {
            break
        }
        let x = v_0.args[0]
        if not (rc < 16) {
            break
        }
        v.reset(OP_ARM64_SBFX)
        v.aux_int = arm64_bit_field_to_aux_int(arm_bf_aux_int(rc, 16 - rc))
        v.add_arg(x)
        return true
    }
    loop {
        let rc = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_MOV_BREG {
            break
        }
        let x = v_0.args[0]
        if not (rc < 8) {
            break
        }
        v.reset(OP_ARM64_SBFX)
        v.aux_int = arm64_bit_field_to_aux_int(arm_bf_aux_int(rc, 8 - rc))
        v.add_arg(x)
        return true
    }
    loop {
        let sc = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_SBFIZ {
            break
        }
        let bfc = aux_int_to_arm64_bit_field(v_0.aux_int)
        let x = v_0.args[0]
        if not (sc < bfc.lsb()) {
            break
        }
        v.reset(OP_ARM64_SBFIZ)
        v.aux_int = arm64_bit_field_to_aux_int(arm_bf_aux_int(bfc.lsb() - sc, bfc.width()))
        v.add_arg(x)
        return true
    }
    loop {
        let sc = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_SBFIZ {
            break
        }
        let bfc = aux_int_to_arm64_bit_field(v_0.aux_int)
        let x = v_0.args[0]
        if not (sc >= bfc.lsb() and sc < bfc.lsb() + bfc.width()) {
            break
        }
        v.reset(OP_ARM64_SBFX)
        v.aux_int = arm64_bit_field_to_aux_int(arm_bf_aux_int(sc - bfc.lsb(), bfc.lsb() + bfc.width() - sc))
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_srl cmd/compile/internal/ssa.rewriteValueARM64_OpARM64SRL
function rewrite_value_arm64_op_arm64_srl(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        v.reset(OP_ARM64_SR_LCONST)
        v.aux_int = int64_to_aux_int(c & 63)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_ARM64_AN_DCONST or aux_int_to_int64(v_1.aux_int) != 63 {
            break
        }
        let y = v_1.args[0]
        v.reset(OP_ARM64_SRL)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_sr_lconst cmd/compile/internal/ssa.rewriteValueARM64_OpARM64SRLconst
function rewrite_value_arm64_op_arm64_sr_lconst(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let c = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_MOV_DCONST {
            break
        }
        let d = aux_int_to_int64(v_0.aux_int)
        v.reset(OP_ARM64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(((d as uint64) >> (c as uint64)) as int64)
        return true
    }
    loop {
        let c = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_SL_LCONST or aux_int_to_int64(v_0.aux_int) != c {
            break
        }
        let x = v_0.args[0]
        if not (0 < c and c < 64) {
            break
        }
        v.reset(OP_ARM64_AN_DCONST)
        v.aux_int = int64_to_aux_int((1 << ((64 - c) as uint)) - 1)
        v.add_arg(x)
        return true
    }
    loop {
        let rc = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_MOVW_UREG {
            break
        }
        if not (rc >= 32) {
            break
        }
        v.reset(OP_ARM64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(0)
        return true
    }
    loop {
        let rc = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_MOVH_UREG {
            break
        }
        if not (rc >= 16) {
            break
        }
        v.reset(OP_ARM64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(0)
        return true
    }
    loop {
        let rc = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_MOVB_UREG {
            break
        }
        if not (rc >= 8) {
            break
        }
        v.reset(OP_ARM64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(0)
        return true
    }
    loop {
        let rc = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_SL_LCONST {
            break
        }
        let lc = aux_int_to_int64(v_0.aux_int)
        let x = v_0.args[0]
        if not (lc > rc) {
            break
        }
        v.reset(OP_ARM64_UBFIZ)
        v.aux_int = arm64_bit_field_to_aux_int(arm_bf_aux_int(lc - rc, 64 - lc))
        v.add_arg(x)
        return true
    }
    loop {
        let rc = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_SL_LCONST {
            break
        }
        let lc = aux_int_to_int64(v_0.aux_int)
        let x = v_0.args[0]
        if not (lc < rc) {
            break
        }
        v.reset(OP_ARM64_UBFX)
        v.aux_int = arm64_bit_field_to_aux_int(arm_bf_aux_int(rc - lc, 64 - rc))
        v.add_arg(x)
        return true
    }
    loop {
        let rc = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_MOVW_UREG {
            break
        }
        let x = v_0.args[0]
        if not (rc < 32) {
            break
        }
        v.reset(OP_ARM64_UBFX)
        v.aux_int = arm64_bit_field_to_aux_int(arm_bf_aux_int(rc, 32 - rc))
        v.add_arg(x)
        return true
    }
    loop {
        let rc = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_MOVH_UREG {
            break
        }
        let x = v_0.args[0]
        if not (rc < 16) {
            break
        }
        v.reset(OP_ARM64_UBFX)
        v.aux_int = arm64_bit_field_to_aux_int(arm_bf_aux_int(rc, 16 - rc))
        v.add_arg(x)
        return true
    }
    loop {
        let rc = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_MOVB_UREG {
            break
        }
        let x = v_0.args[0]
        if not (rc < 8) {
            break
        }
        v.reset(OP_ARM64_UBFX)
        v.aux_int = arm64_bit_field_to_aux_int(arm_bf_aux_int(rc, 8 - rc))
        v.add_arg(x)
        return true
    }
    loop {
        let sc = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_AN_DCONST {
            break
        }
        let ac = aux_int_to_int64(v_0.aux_int)
        let x = v_0.args[0]
        if not is_arm64_bf_mask(sc, ac, sc) {
            break
        }
        v.reset(OP_ARM64_UBFX)
        v.aux_int = arm64_bit_field_to_aux_int(arm_bf_aux_int(sc, arm64_bf_width(ac, sc)))
        v.add_arg(x)
        return true
    }
    loop {
        let sc = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_UBFX {
            break
        }
        let bfc = aux_int_to_arm64_bit_field(v_0.aux_int)
        let x = v_0.args[0]
        if not (sc < bfc.width()) {
            break
        }
        v.reset(OP_ARM64_UBFX)
        v.aux_int = arm64_bit_field_to_aux_int(arm_bf_aux_int(bfc.lsb() + sc, bfc.width() - sc))
        v.add_arg(x)
        return true
    }
    loop {
        let sc = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_UBFIZ {
            break
        }
        let bfc = aux_int_to_arm64_bit_field(v_0.aux_int)
        let x = v_0.args[0]
        if not (sc == bfc.lsb()) {
            break
        }
        v.reset(OP_ARM64_AN_DCONST)
        v.aux_int = int64_to_aux_int((1 << (bfc.width() as uint)) - 1)
        v.add_arg(x)
        return true
    }
    loop {
        let sc = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_UBFIZ {
            break
        }
        let bfc = aux_int_to_arm64_bit_field(v_0.aux_int)
        let x = v_0.args[0]
        if not (sc < bfc.lsb()) {
            break
        }
        v.reset(OP_ARM64_UBFIZ)
        v.aux_int = arm64_bit_field_to_aux_int(arm_bf_aux_int(bfc.lsb() - sc, bfc.width()))
        v.add_arg(x)
        return true
    }
    loop {
        let sc = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_UBFIZ {
            break
        }
        let bfc = aux_int_to_arm64_bit_field(v_0.aux_int)
        let x = v_0.args[0]
        if not (sc > bfc.lsb() and sc < bfc.lsb() + bfc.width()) {
            break
        }
        v.reset(OP_ARM64_UBFX)
        v.aux_int = arm64_bit_field_to_aux_int(arm_bf_aux_int(sc - bfc.lsb(), bfc.lsb() + bfc.width() - sc))
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_stp cmd/compile/internal/ssa.rewriteValueARM64_OpARM64STP
function rewrite_value_arm64_op_arm64_stp(mutable v: &Value) -> boolean {
    let v_3 = v.args[3]
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let b = v.block
    let config = b.func.config
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_ARM64_AD_DCONST {
            break
        }
        let off2 = aux_int_to_int64(v_0.aux_int)
        let ptr = v_0.args[0]
        let val1 = v_1
        let val2 = v_2
        let mem = v_3
        if not (is32_bit((off1 as int64) + off2) and (ptr.op != OP_SB or not config.ctxt_field.flag_dynlink)) {
            break
        }
        v.reset(OP_ARM64_STP)
        v.aux_int = int32_to_aux_int(off1 + (off2 as int32))
        v.aux = sym_to_aux(sym)
        v.add_arg4(ptr, val1, val2, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP_ARM64_MOV_DADDR {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let ptr = v_0.args[0]
        let val1 = v_1
        let val2 = v_2
        let mem = v_3
        if not (can_merge_sym(sym1, sym2) and is32_bit((off1 as int64) + (off2 as int64)) and (ptr.op != OP_SB or not config.ctxt_field.flag_dynlink)) {
            break
        }
        v.reset(OP_ARM64_STP)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg4(ptr, val1, val2, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_sub cmd/compile/internal/ssa.rewriteValueARM64_OpARM64SUB
function rewrite_value_arm64_op_arm64_sub(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        v.reset(OP_ARM64_SU_BCONST)
        v.aux_int = int64_to_aux_int(c)
        v.add_arg(x)
        return true
    }
    loop {
        let a = v_0
        let l = v_1
        if l.op != OP_ARM64_MUL {
            break
        }
        let y = l.args[1]
        let x = l.args[0]
        if not (l.uses == 1 and clobber(l)) {
            break
        }
        v.reset(OP_ARM64_MSUB)
        v.add_arg3(a, x, y)
        return true
    }
    loop {
        let a = v_0
        let l = v_1
        if l.op != OP_ARM64_MNEG {
            break
        }
        let y = l.args[1]
        let x = l.args[0]
        if not (l.uses == 1 and clobber(l)) {
            break
        }
        v.reset(OP_ARM64_MADD)
        v.add_arg3(a, x, y)
        return true
    }
    loop {
        let a = v_0
        let l = v_1
        if l.op != OP_ARM64_MULW {
            break
        }
        let y = l.args[1]
        let x = l.args[0]
        if not (v.type.size() <= 4 and l.uses == 1 and clobber(l)) {
            break
        }
        v.reset(OP_ARM64_MSUBW)
        v.add_arg3(a, x, y)
        return true
    }
    loop {
        let a = v_0
        let l = v_1
        if l.op != OP_ARM64_MNEGW {
            break
        }
        let y = l.args[1]
        let x = l.args[0]
        if not (v.type.size() <= 4 and l.uses == 1 and clobber(l)) {
            break
        }
        v.reset(OP_ARM64_MADDW)
        v.add_arg3(a, x, y)
        return true
    }
    loop {
        let mutable t = v.type
        let a = v_0
        let p = v_1
        if p.op != OP_ARM64_AD_DCONST {
            break
        }
        let c = aux_int_to_int64(p.aux_int)
        let m = p.args[0]
        if m.op != OP_ARM64_MUL or not (p.uses == 1 and m.uses == 1 and not t.is_ptr_shaped()) {
            break
        }
        v.reset(OP_ARM64_SU_BCONST)
        v.aux_int = int64_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_SUB, v.type)
        v0.add_arg2(a, m)
        v.add_arg(v0)
        return true
    }
    loop {
        let mutable t = v.type
        let a = v_0
        let p = v_1
        if p.op != OP_ARM64_AD_DCONST {
            break
        }
        let c = aux_int_to_int64(p.aux_int)
        let m = p.args[0]
        if m.op != OP_ARM64_MULW or not (p.uses == 1 and m.uses == 1 and not t.is_ptr_shaped()) {
            break
        }
        v.reset(OP_ARM64_SU_BCONST)
        v.aux_int = int64_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_SUB, v.type)
        v0.add_arg2(a, m)
        v.add_arg(v0)
        return true
    }
    loop {
        let mutable t = v.type
        let a = v_0
        let p = v_1
        if p.op != OP_ARM64_AD_DCONST {
            break
        }
        let c = aux_int_to_int64(p.aux_int)
        let m = p.args[0]
        if m.op != OP_ARM64_MNEG or not (p.uses == 1 and m.uses == 1 and not t.is_ptr_shaped()) {
            break
        }
        v.reset(OP_ARM64_SU_BCONST)
        v.aux_int = int64_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_SUB, v.type)
        v0.add_arg2(a, m)
        v.add_arg(v0)
        return true
    }
    loop {
        let mutable t = v.type
        let a = v_0
        let p = v_1
        if p.op != OP_ARM64_AD_DCONST {
            break
        }
        let c = aux_int_to_int64(p.aux_int)
        let m = p.args[0]
        if m.op != OP_ARM64_MNEGW or not (p.uses == 1 and m.uses == 1 and not t.is_ptr_shaped()) {
            break
        }
        v.reset(OP_ARM64_SU_BCONST)
        v.aux_int = int64_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_SUB, v.type)
        v0.add_arg2(a, m)
        v.add_arg(v0)
        return true
    }
    loop {
        let mutable t = v.type
        let a = v_0
        let p = v_1
        if p.op != OP_ARM64_SU_BCONST {
            break
        }
        let c = aux_int_to_int64(p.aux_int)
        let m = p.args[0]
        if m.op != OP_ARM64_MUL or not (p.uses == 1 and m.uses == 1 and not t.is_ptr_shaped()) {
            break
        }
        v.reset(OP_ARM64_AD_DCONST)
        v.aux_int = int64_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_SUB, v.type)
        v0.add_arg2(a, m)
        v.add_arg(v0)
        return true
    }
    loop {
        let mutable t = v.type
        let a = v_0
        let p = v_1
        if p.op != OP_ARM64_SU_BCONST {
            break
        }
        let c = aux_int_to_int64(p.aux_int)
        let m = p.args[0]
        if m.op != OP_ARM64_MULW or not (p.uses == 1 and m.uses == 1 and not t.is_ptr_shaped()) {
            break
        }
        v.reset(OP_ARM64_AD_DCONST)
        v.aux_int = int64_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_SUB, v.type)
        v0.add_arg2(a, m)
        v.add_arg(v0)
        return true
    }
    loop {
        let mutable t = v.type
        let a = v_0
        let p = v_1
        if p.op != OP_ARM64_SU_BCONST {
            break
        }
        let c = aux_int_to_int64(p.aux_int)
        let m = p.args[0]
        if m.op != OP_ARM64_MNEG or not (p.uses == 1 and m.uses == 1 and not t.is_ptr_shaped()) {
            break
        }
        v.reset(OP_ARM64_AD_DCONST)
        v.aux_int = int64_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_SUB, v.type)
        v0.add_arg2(a, m)
        v.add_arg(v0)
        return true
    }
    loop {
        let mutable t = v.type
        let a = v_0
        let p = v_1
        if p.op != OP_ARM64_SU_BCONST {
            break
        }
        let c = aux_int_to_int64(p.aux_int)
        let m = p.args[0]
        if m.op != OP_ARM64_MNEGW or not (p.uses == 1 and m.uses == 1 and not t.is_ptr_shaped()) {
            break
        }
        v.reset(OP_ARM64_AD_DCONST)
        v.aux_int = int64_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_SUB, v.type)
        v0.add_arg2(a, m)
        v.add_arg(v0)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_ARM64_NEG {
            break
        }
        let y = v_1.args[0]
        v.reset(OP_ARM64_ADD)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let x = v_0
        if x != v_1 {
            break
        }
        v.reset(OP_ARM64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(0)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_ARM64_SUB {
            break
        }
        let z = v_1.args[1]
        let y = v_1.args[0]
        v.reset(OP_ARM64_SUB)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_ADD, v.type)
        v0.add_arg2(x, z)
        v.add_arg2(v0, y)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_SUB {
            break
        }
        let y = v_0.args[1]
        let x = v_0.args[0]
        let z = v_1
        v.reset(OP_ARM64_SUB)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_ADD, y.type)
        v0.add_arg2(y, z)
        v.add_arg2(x, v0)
        return true
    }
    loop {
        let x0 = v_0
        let x1 = v_1
        if x1.op != OP_ARM64_SL_LCONST {
            break
        }
        let c = aux_int_to_int64(x1.aux_int)
        let y = x1.args[0]
        if not clobber_if_dead(x1) {
            break
        }
        v.reset(OP_ARM64_SU_BSHIFT_LL)
        v.aux_int = int64_to_aux_int(c)
        v.add_arg2(x0, y)
        return true
    }
    loop {
        let x0 = v_0
        let x1 = v_1
        if x1.op != OP_ARM64_SR_LCONST {
            break
        }
        let c = aux_int_to_int64(x1.aux_int)
        let y = x1.args[0]
        if not clobber_if_dead(x1) {
            break
        }
        v.reset(OP_ARM64_SU_BSHIFT_RL)
        v.aux_int = int64_to_aux_int(c)
        v.add_arg2(x0, y)
        return true
    }
    loop {
        let x0 = v_0
        let x1 = v_1
        if x1.op != OP_ARM64_SR_ACONST {
            break
        }
        let c = aux_int_to_int64(x1.aux_int)
        let y = x1.args[0]
        if not clobber_if_dead(x1) {
            break
        }
        v.reset(OP_ARM64_SU_BSHIFT_RA)
        v.aux_int = int64_to_aux_int(c)
        v.add_arg2(x0, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_su_bconst cmd/compile/internal/ssa.rewriteValueARM64_OpARM64SUBconst
function rewrite_value_arm64_op_arm64_su_bconst(mutable v: &Value) -> boolean {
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
        if v_0.op != OP_ARM64_MOV_DCONST {
            break
        }
        let d = aux_int_to_int64(v_0.aux_int)
        v.reset(OP_ARM64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(d - c)
        return true
    }
    loop {
        let c = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_SU_BCONST {
            break
        }
        let d = aux_int_to_int64(v_0.aux_int)
        let x = v_0.args[0]
        v.reset(OP_ARM64_AD_DCONST)
        v.aux_int = int64_to_aux_int(-c - d)
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_AD_DCONST {
            break
        }
        let d = aux_int_to_int64(v_0.aux_int)
        let x = v_0.args[0]
        v.reset(OP_ARM64_AD_DCONST)
        v.aux_int = int64_to_aux_int(-c + d)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_su_bshift_ll cmd/compile/internal/ssa.rewriteValueARM64_OpARM64SUBshiftLL
function rewrite_value_arm64_op_arm64_su_bshift_ll(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let d = aux_int_to_int64(v.aux_int)
        let x = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        v.reset(OP_ARM64_SU_BCONST)
        v.aux_int = int64_to_aux_int(((c as uint64) << (d as uint64)) as int64)
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_SL_LCONST or aux_int_to_int64(v_0.aux_int) != c {
            break
        }
        let x = v_0.args[0]
        if x != v_1 {
            break
        }
        v.reset(OP_ARM64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(0)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_su_bshift_ra cmd/compile/internal/ssa.rewriteValueARM64_OpARM64SUBshiftRA
function rewrite_value_arm64_op_arm64_su_bshift_ra(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let d = aux_int_to_int64(v.aux_int)
        let x = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        v.reset(OP_ARM64_SU_BCONST)
        v.aux_int = int64_to_aux_int(c >> (d as uint64))
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_SR_ACONST or aux_int_to_int64(v_0.aux_int) != c {
            break
        }
        let x = v_0.args[0]
        if x != v_1 {
            break
        }
        v.reset(OP_ARM64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(0)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_su_bshift_rl cmd/compile/internal/ssa.rewriteValueARM64_OpARM64SUBshiftRL
function rewrite_value_arm64_op_arm64_su_bshift_rl(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let d = aux_int_to_int64(v.aux_int)
        let x = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        v.reset(OP_ARM64_SU_BCONST)
        v.aux_int = int64_to_aux_int(((c as uint64) >> (d as uint64)) as int64)
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_SR_LCONST or aux_int_to_int64(v_0.aux_int) != c {
            break
        }
        let x = v_0.args[0]
        if x != v_1 {
            break
        }
        v.reset(OP_ARM64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(0)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_tst cmd/compile/internal/ssa.rewriteValueARM64_OpARM64TST
function rewrite_value_arm64_op_arm64_tst(mutable v: &Value) -> boolean {
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                if v_1.op != OP_ARM64_MOV_DCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int64(v_1.aux_int)
                v.reset(OP_ARM64_TS_TCONST)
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
                if x1.op != OP_ARM64_SL_LCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int64(x1.aux_int)
                let y = x1.args[0]
                if not clobber_if_dead(x1) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_ARM64_TS_TSHIFT_LL)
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
                let x0 = v_0
                let x1 = v_1
                if x1.op != OP_ARM64_SR_LCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int64(x1.aux_int)
                let y = x1.args[0]
                if not clobber_if_dead(x1) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_ARM64_TS_TSHIFT_RL)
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
                let x0 = v_0
                let x1 = v_1
                if x1.op != OP_ARM64_SR_ACONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int64(x1.aux_int)
                let y = x1.args[0]
                if not clobber_if_dead(x1) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_ARM64_TS_TSHIFT_RA)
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
                let x0 = v_0
                let x1 = v_1
                if x1.op != OP_ARM64_RO_RCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int64(x1.aux_int)
                let y = x1.args[0]
                if not clobber_if_dead(x1) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_ARM64_TS_TSHIFT_RO)
                v.aux_int = int64_to_aux_int(c)
                v.add_arg2(x0, y)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_tstw cmd/compile/internal/ssa.rewriteValueARM64_OpARM64TSTW
function rewrite_value_arm64_op_arm64_tstw(mutable v: &Value) -> boolean {
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                if v_1.op != OP_ARM64_MOV_DCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int64(v_1.aux_int)
                v.reset(OP_ARM64_TST_WCONST)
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

//go:linkname rewrite_value_arm64_op_arm64_tst_wconst cmd/compile/internal/ssa.rewriteValueARM64_OpARM64TSTWconst
function rewrite_value_arm64_op_arm64_tst_wconst(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let y = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_ARM64_MOV_DCONST {
            break
        }
        let x = aux_int_to_int64(v_0.aux_int)
        v.reset(OP_ARM64_FLAG_CONSTANT)
        v.aux_int = flag_constant_to_aux_int(logic_flags32((x as int32) & y))
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_ts_tconst cmd/compile/internal/ssa.rewriteValueARM64_OpARM64TSTconst
function rewrite_value_arm64_op_arm64_ts_tconst(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let y = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_MOV_DCONST {
            break
        }
        let x = aux_int_to_int64(v_0.aux_int)
        v.reset(OP_ARM64_FLAG_CONSTANT)
        v.aux_int = flag_constant_to_aux_int(logic_flags64(x & y))
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_ts_tshift_ll cmd/compile/internal/ssa.rewriteValueARM64_OpARM64TSTshiftLL
function rewrite_value_arm64_op_arm64_ts_tshift_ll(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let d = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let x = v_1
        v.reset(OP_ARM64_TS_TCONST)
        v.aux_int = int64_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_SL_LCONST, x.type)
        v0.aux_int = int64_to_aux_int(d)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    loop {
        let d = aux_int_to_int64(v.aux_int)
        let x = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        v.reset(OP_ARM64_TS_TCONST)
        v.aux_int = int64_to_aux_int(((c as uint64) << (d as uint64)) as int64)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_ts_tshift_ra cmd/compile/internal/ssa.rewriteValueARM64_OpARM64TSTshiftRA
function rewrite_value_arm64_op_arm64_ts_tshift_ra(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let d = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let x = v_1
        v.reset(OP_ARM64_TS_TCONST)
        v.aux_int = int64_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_SR_ACONST, x.type)
        v0.aux_int = int64_to_aux_int(d)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    loop {
        let d = aux_int_to_int64(v.aux_int)
        let x = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        v.reset(OP_ARM64_TS_TCONST)
        v.aux_int = int64_to_aux_int(c >> (d as uint64))
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_ts_tshift_rl cmd/compile/internal/ssa.rewriteValueARM64_OpARM64TSTshiftRL
function rewrite_value_arm64_op_arm64_ts_tshift_rl(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let d = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let x = v_1
        v.reset(OP_ARM64_TS_TCONST)
        v.aux_int = int64_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_SR_LCONST, x.type)
        v0.aux_int = int64_to_aux_int(d)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    loop {
        let d = aux_int_to_int64(v.aux_int)
        let x = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        v.reset(OP_ARM64_TS_TCONST)
        v.aux_int = int64_to_aux_int(((c as uint64) >> (d as uint64)) as int64)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_ts_tshift_ro cmd/compile/internal/ssa.rewriteValueARM64_OpARM64TSTshiftRO
function rewrite_value_arm64_op_arm64_ts_tshift_ro(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let d = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let x = v_1
        v.reset(OP_ARM64_TS_TCONST)
        v.aux_int = int64_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_RO_RCONST, x.type)
        v0.aux_int = int64_to_aux_int(d)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    loop {
        let d = aux_int_to_int64(v.aux_int)
        let x = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        v.reset(OP_ARM64_TS_TCONST)
        v.aux_int = int64_to_aux_int(rotate_right64(c, d))
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_ubfiz cmd/compile/internal/ssa.rewriteValueARM64_OpARM64UBFIZ
function rewrite_value_arm64_op_arm64_ubfiz(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let bfc = aux_int_to_arm64_bit_field(v.aux_int)
        if v_0.op != OP_ARM64_SL_LCONST {
            break
        }
        let sc = aux_int_to_int64(v_0.aux_int)
        let x = v_0.args[0]
        if not (sc < bfc.width()) {
            break
        }
        v.reset(OP_ARM64_UBFIZ)
        v.aux_int = arm64_bit_field_to_aux_int(arm_bf_aux_int(bfc.lsb() + sc, bfc.width() - sc))
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_ubfx cmd/compile/internal/ssa.rewriteValueARM64_OpARM64UBFX
function rewrite_value_arm64_op_arm64_ubfx(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let bfc = aux_int_to_arm64_bit_field(v.aux_int)
        if v_0.op != OP_ARM64_AN_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let x = v_0.args[0]
        if not (is_arm64_bf_mask(0, c, 0) and bfc.lsb() + bfc.width() <= arm64_bf_width(c, 0)) {
            break
        }
        v.reset(OP_ARM64_UBFX)
        v.aux_int = arm64_bit_field_to_aux_int(bfc)
        v.add_arg(x)
        return true
    }
    loop {
        let bfc = aux_int_to_arm64_bit_field(v.aux_int)
        let e = v_0
        if e.op != OP_ARM64_MOVW_UREG {
            break
        }
        let x = e.args[0]
        if not (e.uses == 1 and bfc.lsb() < 32) {
            break
        }
        v.reset(OP_ARM64_UBFX)
        v.aux_int = arm64_bit_field_to_aux_int(arm_bf_aux_int(bfc.lsb(), min(bfc.width(), 32 - bfc.lsb())))
        v.add_arg(x)
        return true
    }
    loop {
        let bfc = aux_int_to_arm64_bit_field(v.aux_int)
        let e = v_0
        if e.op != OP_ARM64_MOVH_UREG {
            break
        }
        let x = e.args[0]
        if not (e.uses == 1 and bfc.lsb() < 16) {
            break
        }
        v.reset(OP_ARM64_UBFX)
        v.aux_int = arm64_bit_field_to_aux_int(arm_bf_aux_int(bfc.lsb(), min(bfc.width(), 16 - bfc.lsb())))
        v.add_arg(x)
        return true
    }
    loop {
        let bfc = aux_int_to_arm64_bit_field(v.aux_int)
        let e = v_0
        if e.op != OP_ARM64_MOVB_UREG {
            break
        }
        let x = e.args[0]
        if not (e.uses == 1 and bfc.lsb() < 8) {
            break
        }
        v.reset(OP_ARM64_UBFX)
        v.aux_int = arm64_bit_field_to_aux_int(arm_bf_aux_int(bfc.lsb(), min(bfc.width(), 8 - bfc.lsb())))
        v.add_arg(x)
        return true
    }
    loop {
        let bfc = aux_int_to_arm64_bit_field(v.aux_int)
        if v_0.op != OP_ARM64_SR_LCONST {
            break
        }
        let sc = aux_int_to_int64(v_0.aux_int)
        let x = v_0.args[0]
        if not (sc + bfc.width() + bfc.lsb() < 64) {
            break
        }
        v.reset(OP_ARM64_UBFX)
        v.aux_int = arm64_bit_field_to_aux_int(arm_bf_aux_int(bfc.lsb() + sc, bfc.width()))
        v.add_arg(x)
        return true
    }
    loop {
        let bfc = aux_int_to_arm64_bit_field(v.aux_int)
        if v_0.op != OP_ARM64_SL_LCONST {
            break
        }
        let sc = aux_int_to_int64(v_0.aux_int)
        let x = v_0.args[0]
        if not (sc == bfc.lsb()) {
            break
        }
        v.reset(OP_ARM64_AN_DCONST)
        v.aux_int = int64_to_aux_int((1 << (bfc.width() as uint)) - 1)
        v.add_arg(x)
        return true
    }
    loop {
        let bfc = aux_int_to_arm64_bit_field(v.aux_int)
        if v_0.op != OP_ARM64_SL_LCONST {
            break
        }
        let sc = aux_int_to_int64(v_0.aux_int)
        let x = v_0.args[0]
        if not (sc < bfc.lsb()) {
            break
        }
        v.reset(OP_ARM64_UBFX)
        v.aux_int = arm64_bit_field_to_aux_int(arm_bf_aux_int(bfc.lsb() - sc, bfc.width()))
        v.add_arg(x)
        return true
    }
    loop {
        let bfc = aux_int_to_arm64_bit_field(v.aux_int)
        if v_0.op != OP_ARM64_SL_LCONST {
            break
        }
        let sc = aux_int_to_int64(v_0.aux_int)
        let x = v_0.args[0]
        if not (sc > bfc.lsb() and sc < bfc.lsb() + bfc.width()) {
            break
        }
        v.reset(OP_ARM64_UBFIZ)
        v.aux_int = arm64_bit_field_to_aux_int(arm_bf_aux_int(sc - bfc.lsb(), bfc.lsb() + bfc.width() - sc))
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_udiv cmd/compile/internal/ssa.rewriteValueARM64_OpARM64UDIV
function rewrite_value_arm64_op_arm64_udiv(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if v_1.op != OP_ARM64_MOV_DCONST or aux_int_to_int64(v_1.aux_int) != 1 {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        if not is_power_of_two(c) {
            break
        }
        v.reset(OP_ARM64_SR_LCONST)
        v.aux_int = int64_to_aux_int(log64(c))
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let d = aux_int_to_int64(v_1.aux_int)
        if not (d != 0) {
            break
        }
        v.reset(OP_ARM64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(((c as uint64) / (d as uint64)) as int64)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_udivw cmd/compile/internal/ssa.rewriteValueARM64_OpARM64UDIVW
function rewrite_value_arm64_op_arm64_udivw(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        if not (c as uint32 == 1) {
            break
        }
        v.reset(OP_ARM64_MOVW_UREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        if not (is_power_of_two(c) and is32_bit(c)) {
            break
        }
        v.reset(OP_ARM64_SR_LCONST)
        v.aux_int = int64_to_aux_int(log64(c))
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_MOVW_UREG, v.type)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let d = aux_int_to_int64(v_1.aux_int)
        if not (d != 0) {
            break
        }
        v.reset(OP_ARM64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(((c as uint32) / (d as uint32)) as int64)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_umod cmd/compile/internal/ssa.rewriteValueARM64_OpARM64UMOD
function rewrite_value_arm64_op_arm64_umod(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        if v.type != typ.u_int64 {
            break
        }
        let x = v_0
        let y = v_1
        v.reset(OP_ARM64_MSUB)
        v.type = typ.u_int64
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_UDIV, typ.u_int64)
        v0.add_arg2(x, y)
        v.add_arg3(x, y, v0)
        return true
    }
    loop {
        if v_1.op != OP_ARM64_MOV_DCONST or aux_int_to_int64(v_1.aux_int) != 1 {
            break
        }
        v.reset(OP_ARM64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(0)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        if not is_power_of_two(c) {
            break
        }
        v.reset(OP_ARM64_AN_DCONST)
        v.aux_int = int64_to_aux_int(c - 1)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let d = aux_int_to_int64(v_1.aux_int)
        if not (d != 0) {
            break
        }
        v.reset(OP_ARM64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(((c as uint64) % (d as uint64)) as int64)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_umodw cmd/compile/internal/ssa.rewriteValueARM64_OpARM64UMODW
function rewrite_value_arm64_op_arm64_umodw(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        if v.type != typ.u_int32 {
            break
        }
        let x = v_0
        let y = v_1
        v.reset(OP_ARM64_MSUBW)
        v.type = typ.u_int32
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_UDIVW, typ.u_int32)
        v0.add_arg2(x, y)
        v.add_arg3(x, y, v0)
        return true
    }
    loop {
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        if not (c as uint32 == 1) {
            break
        }
        v.reset(OP_ARM64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(0)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        if not (is_power_of_two(c) and is32_bit(c)) {
            break
        }
        v.reset(OP_ARM64_AN_DCONST)
        v.aux_int = int64_to_aux_int(c - 1)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let d = aux_int_to_int64(v_1.aux_int)
        if not (d != 0) {
            break
        }
        v.reset(OP_ARM64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(((c as uint32) % (d as uint32)) as int64)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_vbif16_b cmd/compile/internal/ssa.rewriteValueARM64_OpARM64VBIF16B
function rewrite_value_arm64_op_arm64_vbif16_b(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        let y = v_1
        if v_2.op != OP_ARM64_VNOT16_B {
            break
        }
        let mask = v_2.args[0]
        v.reset(OP_ARM64_VBIT16_B)
        v.add_arg3(x, y, mask)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_vbit16_b cmd/compile/internal/ssa.rewriteValueARM64_OpARM64VBIT16B
function rewrite_value_arm64_op_arm64_vbit16_b(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        let y = v_1
        if v_2.op != OP_ARM64_VNOT16_B {
            break
        }
        let mask = v_2.args[0]
        v.reset(OP_ARM64_VBIF16_B)
        v.add_arg3(x, y, mask)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_vdup_bbcast cmd/compile/internal/ssa.rewriteValueARM64_OpARM64VDUPBbcast
function rewrite_value_arm64_op_arm64_vdup_bbcast(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let i = aux_int_to_uint8(v.aux_int)
        if v_0.op != OP_ARM64_VMOV_BINS {
            break
        }
        let j = aux_int_to_uint8(v_0.aux_int)
        _ = v_0.args[1]
        let v_0_1 = v_0.args[1]
        if v_0_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0_1.aux_int)
        if not (i == j and c >= -128 and c <= 255) {
            break
        }
        v.reset(OP_ARM64_VMOVI16_B)
        v.aux_int = uint8_to_aux_int(c as uint8)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_vfcvtl4_s cmd/compile/internal/ssa.rewriteValueARM64_OpARM64VFCVTL4S
function rewrite_value_arm64_op_arm64_vfcvtl4_s(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP_ARM64_VDUP_DEXTR or aux_int_to_uint8(v_0.aux_int) != 1 {
            break
        }
        let x = v_0.args[0]
        v.reset(OP_ARM64_VFCVTL2_4_S)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_vmov_dins0 cmd/compile/internal/ssa.rewriteValueARM64_OpARM64VMOVDins0
function rewrite_value_arm64_op_arm64_vmov_dins0(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        if aux_int_to_uint8(v.aux_int) != 1 {
            break
        }
        let dst = v_0
        if v_1.op != OP_ARM64_VDUP_DEXTR or aux_int_to_uint8(v_1.aux_int) != 0 {
            break
        }
        let v_1_0 = v_1.args[0]
        if v_1_0.op != OP_ARM64_VFCVTN2_D {
            break
        }
        let y = v_1_0.args[0]
        v.reset(OP_ARM64_VFCVTN2_2_D)
        v.add_arg2(dst, y)
        return true
    }
    loop {
        if aux_int_to_uint8(v.aux_int) != 1 {
            break
        }
        let dst = v_0
        if v_1.op != OP_ARM64_VDUP_DEXTR or aux_int_to_uint8(v_1.aux_int) != 0 {
            break
        }
        let v_1_0 = v_1.args[0]
        if v_1_0.op != OP_ARM64_VSHRN2_D {
            break
        }
        let c = aux_int_to_uint8(v_1_0.aux_int)
        let y = v_1_0.args[0]
        v.reset(OP_ARM64_VSHRN2_2_D)
        v.aux_int = uint8_to_aux_int(c)
        v.add_arg2(dst, y)
        return true
    }
    loop {
        if aux_int_to_uint8(v.aux_int) != 1 {
            break
        }
        let dst = v_0
        if v_1.op != OP_ARM64_VDUP_DEXTR or aux_int_to_uint8(v_1.aux_int) != 0 {
            break
        }
        let v_1_0 = v_1.args[0]
        if v_1_0.op != OP_ARM64_VSHRN4_S {
            break
        }
        let c = aux_int_to_uint8(v_1_0.aux_int)
        let y = v_1_0.args[0]
        v.reset(OP_ARM64_VSHRN2_4_S)
        v.aux_int = uint8_to_aux_int(c)
        v.add_arg2(dst, y)
        return true
    }
    loop {
        if aux_int_to_uint8(v.aux_int) != 1 {
            break
        }
        let dst = v_0
        if v_1.op != OP_ARM64_VDUP_DEXTR or aux_int_to_uint8(v_1.aux_int) != 0 {
            break
        }
        let v_1_0 = v_1.args[0]
        if v_1_0.op != OP_ARM64_VSHRN8_H {
            break
        }
        let c = aux_int_to_uint8(v_1_0.aux_int)
        let y = v_1_0.args[0]
        v.reset(OP_ARM64_VSHRN2_8_H)
        v.aux_int = uint8_to_aux_int(c)
        v.add_arg2(dst, y)
        return true
    }
    loop {
        if aux_int_to_uint8(v.aux_int) != 1 {
            break
        }
        let dst = v_0
        if v_1.op != OP_ARM64_VDUP_DEXTR or aux_int_to_uint8(v_1.aux_int) != 0 {
            break
        }
        let v_1_0 = v_1.args[0]
        if v_1_0.op != OP_ARM64_VSQXTN2_D {
            break
        }
        let y = v_1_0.args[0]
        v.reset(OP_ARM64_VSQXTN2_2_D)
        v.add_arg2(dst, y)
        return true
    }
    loop {
        if aux_int_to_uint8(v.aux_int) != 1 {
            break
        }
        let dst = v_0
        if v_1.op != OP_ARM64_VDUP_DEXTR or aux_int_to_uint8(v_1.aux_int) != 0 {
            break
        }
        let v_1_0 = v_1.args[0]
        if v_1_0.op != OP_ARM64_VSQXTN4_S {
            break
        }
        let y = v_1_0.args[0]
        v.reset(OP_ARM64_VSQXTN2_4_S)
        v.add_arg2(dst, y)
        return true
    }
    loop {
        if aux_int_to_uint8(v.aux_int) != 1 {
            break
        }
        let dst = v_0
        if v_1.op != OP_ARM64_VDUP_DEXTR or aux_int_to_uint8(v_1.aux_int) != 0 {
            break
        }
        let v_1_0 = v_1.args[0]
        if v_1_0.op != OP_ARM64_VSQXTN8_H {
            break
        }
        let y = v_1_0.args[0]
        v.reset(OP_ARM64_VSQXTN2_8_H)
        v.add_arg2(dst, y)
        return true
    }
    loop {
        if aux_int_to_uint8(v.aux_int) != 1 {
            break
        }
        let dst = v_0
        if v_1.op != OP_ARM64_VDUP_DEXTR or aux_int_to_uint8(v_1.aux_int) != 0 {
            break
        }
        let v_1_0 = v_1.args[0]
        if v_1_0.op != OP_ARM64_VSQXTUN2_D {
            break
        }
        let y = v_1_0.args[0]
        v.reset(OP_ARM64_VSQXTUN2_2_D)
        v.add_arg2(dst, y)
        return true
    }
    loop {
        if aux_int_to_uint8(v.aux_int) != 1 {
            break
        }
        let dst = v_0
        if v_1.op != OP_ARM64_VDUP_DEXTR or aux_int_to_uint8(v_1.aux_int) != 0 {
            break
        }
        let v_1_0 = v_1.args[0]
        if v_1_0.op != OP_ARM64_VSQXTUN4_S {
            break
        }
        let y = v_1_0.args[0]
        v.reset(OP_ARM64_VSQXTUN2_4_S)
        v.add_arg2(dst, y)
        return true
    }
    loop {
        if aux_int_to_uint8(v.aux_int) != 1 {
            break
        }
        let dst = v_0
        if v_1.op != OP_ARM64_VDUP_DEXTR or aux_int_to_uint8(v_1.aux_int) != 0 {
            break
        }
        let v_1_0 = v_1.args[0]
        if v_1_0.op != OP_ARM64_VSQXTUN8_H {
            break
        }
        let y = v_1_0.args[0]
        v.reset(OP_ARM64_VSQXTUN2_8_H)
        v.add_arg2(dst, y)
        return true
    }
    loop {
        if aux_int_to_uint8(v.aux_int) != 1 {
            break
        }
        let dst = v_0
        if v_1.op != OP_ARM64_VDUP_DEXTR or aux_int_to_uint8(v_1.aux_int) != 0 {
            break
        }
        let v_1_0 = v_1.args[0]
        if v_1_0.op != OP_ARM64_VUQXTN2_D {
            break
        }
        let y = v_1_0.args[0]
        v.reset(OP_ARM64_VUQXTN2_2_D)
        v.add_arg2(dst, y)
        return true
    }
    loop {
        if aux_int_to_uint8(v.aux_int) != 1 {
            break
        }
        let dst = v_0
        if v_1.op != OP_ARM64_VDUP_DEXTR or aux_int_to_uint8(v_1.aux_int) != 0 {
            break
        }
        let v_1_0 = v_1.args[0]
        if v_1_0.op != OP_ARM64_VUQXTN4_S {
            break
        }
        let y = v_1_0.args[0]
        v.reset(OP_ARM64_VUQXTN2_4_S)
        v.add_arg2(dst, y)
        return true
    }
    loop {
        if aux_int_to_uint8(v.aux_int) != 1 {
            break
        }
        let dst = v_0
        if v_1.op != OP_ARM64_VDUP_DEXTR or aux_int_to_uint8(v_1.aux_int) != 0 {
            break
        }
        let v_1_0 = v_1.args[0]
        if v_1_0.op != OP_ARM64_VUQXTN8_H {
            break
        }
        let y = v_1_0.args[0]
        v.reset(OP_ARM64_VUQXTN2_8_H)
        v.add_arg2(dst, y)
        return true
    }
    loop {
        if aux_int_to_uint8(v.aux_int) != 1 {
            break
        }
        let dst = v_0
        if v_1.op != OP_ARM64_VDUP_DEXTR or aux_int_to_uint8(v_1.aux_int) != 0 {
            break
        }
        let v_1_0 = v_1.args[0]
        if v_1_0.op != OP_ARM64_VXTN2_D {
            break
        }
        let y = v_1_0.args[0]
        v.reset(OP_ARM64_VXTN2_2_D)
        v.add_arg2(dst, y)
        return true
    }
    loop {
        if aux_int_to_uint8(v.aux_int) != 1 {
            break
        }
        let dst = v_0
        if v_1.op != OP_ARM64_VDUP_DEXTR or aux_int_to_uint8(v_1.aux_int) != 0 {
            break
        }
        let v_1_0 = v_1.args[0]
        if v_1_0.op != OP_ARM64_VXTN4_S {
            break
        }
        let y = v_1_0.args[0]
        v.reset(OP_ARM64_VXTN2_4_S)
        v.add_arg2(dst, y)
        return true
    }
    loop {
        if aux_int_to_uint8(v.aux_int) != 1 {
            break
        }
        let dst = v_0
        if v_1.op != OP_ARM64_VDUP_DEXTR or aux_int_to_uint8(v_1.aux_int) != 0 {
            break
        }
        let v_1_0 = v_1.args[0]
        if v_1_0.op != OP_ARM64_VXTN8_H {
            break
        }
        let y = v_1_0.args[0]
        v.reset(OP_ARM64_VXTN2_8_H)
        v.add_arg2(dst, y)
        return true
    }
    loop {
        if aux_int_to_uint8(v.aux_int) != 0 or v_0.op != OP_ARM64_VMOVI16_B or aux_int_to_uint8(v_0.aux_int) != 0 {
            break
        }
        let y = v_1
        if y.op != OP_ARM64_VDUP_DEXTR {
            break
        }
        v.copy_of(y)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_vmov_sins0 cmd/compile/internal/ssa.rewriteValueARM64_OpARM64VMOVSins0
function rewrite_value_arm64_op_arm64_vmov_sins0(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        if aux_int_to_uint8(v.aux_int) != 0 or v_0.op != OP_ARM64_VMOVI16_B or aux_int_to_uint8(v_0.aux_int) != 0 {
            break
        }
        let y = v_1
        if y.op != OP_ARM64_VDUP_SEXTR {
            break
        }
        v.copy_of(y)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_vpmull2_d cmd/compile/internal/ssa.rewriteValueARM64_OpARM64VPMULL2D
function rewrite_value_arm64_op_arm64_vpmull2_d(mutable v: &Value) -> boolean {
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                if v_0.op != OP_ARM64_VDUP_DEXTR or aux_int_to_uint8(v_0.aux_int) != 1 {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let x = v_0.args[0]
                if v_1.op != OP_ARM64_VDUP_DEXTR or aux_int_to_uint8(v_1.aux_int) != 1 {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let y = v_1.args[0]
                v.reset(OP_ARM64_VPMULL2_2_D)
                v.add_arg2(x, y)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_vshl16_b cmd/compile/internal/ssa.rewriteValueARM64_OpARM64VSHL16B
function rewrite_value_arm64_op_arm64_vshl16_b(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let a = aux_int_to_uint8(v.aux_int)
        let x = v_0
        if not (a == 0) {
            break
        }
        v.copy_of(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_vshl2_d cmd/compile/internal/ssa.rewriteValueARM64_OpARM64VSHL2D
function rewrite_value_arm64_op_arm64_vshl2_d(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let a = aux_int_to_uint8(v.aux_int)
        let x = v_0
        if not (a == 0) {
            break
        }
        v.copy_of(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_vshl4_s cmd/compile/internal/ssa.rewriteValueARM64_OpARM64VSHL4S
function rewrite_value_arm64_op_arm64_vshl4_s(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let a = aux_int_to_uint8(v.aux_int)
        let x = v_0
        if not (a == 0) {
            break
        }
        v.copy_of(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_vshl8_h cmd/compile/internal/ssa.rewriteValueARM64_OpARM64VSHL8H
function rewrite_value_arm64_op_arm64_vshl8_h(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let a = aux_int_to_uint8(v.aux_int)
        let x = v_0
        if not (a == 0) {
            break
        }
        v.copy_of(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_vshrn2_d cmd/compile/internal/ssa.rewriteValueARM64_OpARM64VSHRN2D
function rewrite_value_arm64_op_arm64_vshrn2_d(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if aux_int_to_uint8(v.aux_int) != 0 {
            break
        }
        let x = v_0
        v.reset(OP_ARM64_VXTN2_D)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_vshrn4_s cmd/compile/internal/ssa.rewriteValueARM64_OpARM64VSHRN4S
function rewrite_value_arm64_op_arm64_vshrn4_s(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if aux_int_to_uint8(v.aux_int) != 0 {
            break
        }
        let x = v_0
        v.reset(OP_ARM64_VXTN4_S)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_vshrn8_h cmd/compile/internal/ssa.rewriteValueARM64_OpARM64VSHRN8H
function rewrite_value_arm64_op_arm64_vshrn8_h(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if aux_int_to_uint8(v.aux_int) != 0 {
            break
        }
        let x = v_0
        v.reset(OP_ARM64_VXTN8_H)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_vsmull16_b cmd/compile/internal/ssa.rewriteValueARM64_OpARM64VSMULL16B
function rewrite_value_arm64_op_arm64_vsmull16_b(mutable v: &Value) -> boolean {
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                if v_0.op != OP_ARM64_VDUP_DEXTR or aux_int_to_uint8(v_0.aux_int) != 1 {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let x = v_0.args[0]
                if v_1.op != OP_ARM64_VDUP_DEXTR or aux_int_to_uint8(v_1.aux_int) != 1 {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let y = v_1.args[0]
                v.reset(OP_ARM64_VSMULL2_16_B)
                v.add_arg2(x, y)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_vsmull4_s cmd/compile/internal/ssa.rewriteValueARM64_OpARM64VSMULL4S
function rewrite_value_arm64_op_arm64_vsmull4_s(mutable v: &Value) -> boolean {
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                if v_0.op != OP_ARM64_VDUP_DEXTR or aux_int_to_uint8(v_0.aux_int) != 1 {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let x = v_0.args[0]
                if v_1.op != OP_ARM64_VDUP_DEXTR or aux_int_to_uint8(v_1.aux_int) != 1 {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let y = v_1.args[0]
                v.reset(OP_ARM64_VSMULL2_4_S)
                v.add_arg2(x, y)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_vsmull8_h cmd/compile/internal/ssa.rewriteValueARM64_OpARM64VSMULL8H
function rewrite_value_arm64_op_arm64_vsmull8_h(mutable v: &Value) -> boolean {
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                if v_0.op != OP_ARM64_VDUP_DEXTR or aux_int_to_uint8(v_0.aux_int) != 1 {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let x = v_0.args[0]
                if v_1.op != OP_ARM64_VDUP_DEXTR or aux_int_to_uint8(v_1.aux_int) != 1 {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let y = v_1.args[0]
                v.reset(OP_ARM64_VSMULL2_8_H)
                v.add_arg2(x, y)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_vsqshl16_bconst cmd/compile/internal/ssa.rewriteValueARM64_OpARM64VSQSHL16Bconst
function rewrite_value_arm64_op_arm64_vsqshl16_bconst(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let a = aux_int_to_uint8(v.aux_int)
        let x = v_0
        if not (a == 0) {
            break
        }
        v.copy_of(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_vsqshl2_dconst cmd/compile/internal/ssa.rewriteValueARM64_OpARM64VSQSHL2Dconst
function rewrite_value_arm64_op_arm64_vsqshl2_dconst(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let a = aux_int_to_uint8(v.aux_int)
        let x = v_0
        if not (a == 0) {
            break
        }
        v.copy_of(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_vsqshl4_sconst cmd/compile/internal/ssa.rewriteValueARM64_OpARM64VSQSHL4Sconst
function rewrite_value_arm64_op_arm64_vsqshl4_sconst(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let a = aux_int_to_uint8(v.aux_int)
        let x = v_0
        if not (a == 0) {
            break
        }
        v.copy_of(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_vsqshl8_hconst cmd/compile/internal/ssa.rewriteValueARM64_OpARM64VSQSHL8Hconst
function rewrite_value_arm64_op_arm64_vsqshl8_hconst(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let a = aux_int_to_uint8(v.aux_int)
        let x = v_0
        if not (a == 0) {
            break
        }
        v.copy_of(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_vsshll16_b cmd/compile/internal/ssa.rewriteValueARM64_OpARM64VSSHLL16B
function rewrite_value_arm64_op_arm64_vsshll16_b(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let a = aux_int_to_uint8(v.aux_int)
        if v_0.op != OP_ARM64_VDUP_DEXTR or aux_int_to_uint8(v_0.aux_int) != 1 {
            break
        }
        let x = v_0.args[0]
        v.reset(OP_ARM64_VSSHLL2_16_B)
        v.aux_int = uint8_to_aux_int(a)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_vsshll4_s cmd/compile/internal/ssa.rewriteValueARM64_OpARM64VSSHLL4S
function rewrite_value_arm64_op_arm64_vsshll4_s(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let a = aux_int_to_uint8(v.aux_int)
        if v_0.op != OP_ARM64_VDUP_DEXTR or aux_int_to_uint8(v_0.aux_int) != 1 {
            break
        }
        let x = v_0.args[0]
        v.reset(OP_ARM64_VSSHLL2_4_S)
        v.aux_int = uint8_to_aux_int(a)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_vsshll8_h cmd/compile/internal/ssa.rewriteValueARM64_OpARM64VSSHLL8H
function rewrite_value_arm64_op_arm64_vsshll8_h(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let a = aux_int_to_uint8(v.aux_int)
        if v_0.op != OP_ARM64_VDUP_DEXTR or aux_int_to_uint8(v_0.aux_int) != 1 {
            break
        }
        let x = v_0.args[0]
        v.reset(OP_ARM64_VSSHLL2_8_H)
        v.aux_int = uint8_to_aux_int(a)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_vsshr16_b cmd/compile/internal/ssa.rewriteValueARM64_OpARM64VSSHR16B
function rewrite_value_arm64_op_arm64_vsshr16_b(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let a = aux_int_to_uint8(v.aux_int)
        let x = v_0
        if not (a == 0) {
            break
        }
        v.copy_of(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_vsshr2_d cmd/compile/internal/ssa.rewriteValueARM64_OpARM64VSSHR2D
function rewrite_value_arm64_op_arm64_vsshr2_d(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let a = aux_int_to_uint8(v.aux_int)
        let x = v_0
        if not (a == 0) {
            break
        }
        v.copy_of(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_vsshr4_s cmd/compile/internal/ssa.rewriteValueARM64_OpARM64VSSHR4S
function rewrite_value_arm64_op_arm64_vsshr4_s(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let a = aux_int_to_uint8(v.aux_int)
        let x = v_0
        if not (a == 0) {
            break
        }
        v.copy_of(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_vsshr8_h cmd/compile/internal/ssa.rewriteValueARM64_OpARM64VSSHR8H
function rewrite_value_arm64_op_arm64_vsshr8_h(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let a = aux_int_to_uint8(v.aux_int)
        let x = v_0
        if not (a == 0) {
            break
        }
        v.copy_of(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_vsxtl16_b cmd/compile/internal/ssa.rewriteValueARM64_OpARM64VSXTL16B
function rewrite_value_arm64_op_arm64_vsxtl16_b(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP_ARM64_VDUP_DEXTR or aux_int_to_uint8(v_0.aux_int) != 1 {
            break
        }
        let x = v_0.args[0]
        v.reset(OP_ARM64_VSXTL2_16_B)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_vsxtl4_s cmd/compile/internal/ssa.rewriteValueARM64_OpARM64VSXTL4S
function rewrite_value_arm64_op_arm64_vsxtl4_s(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP_ARM64_VDUP_DEXTR or aux_int_to_uint8(v_0.aux_int) != 1 {
            break
        }
        let x = v_0.args[0]
        v.reset(OP_ARM64_VSXTL2_4_S)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_vsxtl8_h cmd/compile/internal/ssa.rewriteValueARM64_OpARM64VSXTL8H
function rewrite_value_arm64_op_arm64_vsxtl8_h(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP_ARM64_VDUP_DEXTR or aux_int_to_uint8(v_0.aux_int) != 1 {
            break
        }
        let x = v_0.args[0]
        v.reset(OP_ARM64_VSXTL2_8_H)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_vumull16_b cmd/compile/internal/ssa.rewriteValueARM64_OpARM64VUMULL16B
function rewrite_value_arm64_op_arm64_vumull16_b(mutable v: &Value) -> boolean {
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                if v_0.op != OP_ARM64_VDUP_DEXTR or aux_int_to_uint8(v_0.aux_int) != 1 {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let x = v_0.args[0]
                if v_1.op != OP_ARM64_VDUP_DEXTR or aux_int_to_uint8(v_1.aux_int) != 1 {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let y = v_1.args[0]
                v.reset(OP_ARM64_VUMULL2_16_B)
                v.add_arg2(x, y)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_vumull4_s cmd/compile/internal/ssa.rewriteValueARM64_OpARM64VUMULL4S
function rewrite_value_arm64_op_arm64_vumull4_s(mutable v: &Value) -> boolean {
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                if v_0.op != OP_ARM64_VDUP_DEXTR or aux_int_to_uint8(v_0.aux_int) != 1 {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let x = v_0.args[0]
                if v_1.op != OP_ARM64_VDUP_DEXTR or aux_int_to_uint8(v_1.aux_int) != 1 {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let y = v_1.args[0]
                v.reset(OP_ARM64_VUMULL2_4_S)
                v.add_arg2(x, y)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_vumull8_h cmd/compile/internal/ssa.rewriteValueARM64_OpARM64VUMULL8H
function rewrite_value_arm64_op_arm64_vumull8_h(mutable v: &Value) -> boolean {
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                if v_0.op != OP_ARM64_VDUP_DEXTR or aux_int_to_uint8(v_0.aux_int) != 1 {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let x = v_0.args[0]
                if v_1.op != OP_ARM64_VDUP_DEXTR or aux_int_to_uint8(v_1.aux_int) != 1 {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let y = v_1.args[0]
                v.reset(OP_ARM64_VUMULL2_8_H)
                v.add_arg2(x, y)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_vuqshl16_bconst cmd/compile/internal/ssa.rewriteValueARM64_OpARM64VUQSHL16Bconst
function rewrite_value_arm64_op_arm64_vuqshl16_bconst(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let a = aux_int_to_uint8(v.aux_int)
        let x = v_0
        if not (a == 0) {
            break
        }
        v.copy_of(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_vuqshl2_dconst cmd/compile/internal/ssa.rewriteValueARM64_OpARM64VUQSHL2Dconst
function rewrite_value_arm64_op_arm64_vuqshl2_dconst(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let a = aux_int_to_uint8(v.aux_int)
        let x = v_0
        if not (a == 0) {
            break
        }
        v.copy_of(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_vuqshl4_sconst cmd/compile/internal/ssa.rewriteValueARM64_OpARM64VUQSHL4Sconst
function rewrite_value_arm64_op_arm64_vuqshl4_sconst(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let a = aux_int_to_uint8(v.aux_int)
        let x = v_0
        if not (a == 0) {
            break
        }
        v.copy_of(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_vuqshl8_hconst cmd/compile/internal/ssa.rewriteValueARM64_OpARM64VUQSHL8Hconst
function rewrite_value_arm64_op_arm64_vuqshl8_hconst(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let a = aux_int_to_uint8(v.aux_int)
        let x = v_0
        if not (a == 0) {
            break
        }
        v.copy_of(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_vushll16_b cmd/compile/internal/ssa.rewriteValueARM64_OpARM64VUSHLL16B
function rewrite_value_arm64_op_arm64_vushll16_b(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let a = aux_int_to_uint8(v.aux_int)
        if v_0.op != OP_ARM64_VDUP_DEXTR or aux_int_to_uint8(v_0.aux_int) != 1 {
            break
        }
        let x = v_0.args[0]
        v.reset(OP_ARM64_VUSHLL2_16_B)
        v.aux_int = uint8_to_aux_int(a)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_vushll4_s cmd/compile/internal/ssa.rewriteValueARM64_OpARM64VUSHLL4S
function rewrite_value_arm64_op_arm64_vushll4_s(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let a = aux_int_to_uint8(v.aux_int)
        if v_0.op != OP_ARM64_VDUP_DEXTR or aux_int_to_uint8(v_0.aux_int) != 1 {
            break
        }
        let x = v_0.args[0]
        v.reset(OP_ARM64_VUSHLL2_4_S)
        v.aux_int = uint8_to_aux_int(a)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_vushll8_h cmd/compile/internal/ssa.rewriteValueARM64_OpARM64VUSHLL8H
function rewrite_value_arm64_op_arm64_vushll8_h(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let a = aux_int_to_uint8(v.aux_int)
        if v_0.op != OP_ARM64_VDUP_DEXTR or aux_int_to_uint8(v_0.aux_int) != 1 {
            break
        }
        let x = v_0.args[0]
        v.reset(OP_ARM64_VUSHLL2_8_H)
        v.aux_int = uint8_to_aux_int(a)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_vushr16_b cmd/compile/internal/ssa.rewriteValueARM64_OpARM64VUSHR16B
function rewrite_value_arm64_op_arm64_vushr16_b(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let a = aux_int_to_uint8(v.aux_int)
        let x = v_0
        if not (a == 0) {
            break
        }
        v.copy_of(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_vushr2_d cmd/compile/internal/ssa.rewriteValueARM64_OpARM64VUSHR2D
function rewrite_value_arm64_op_arm64_vushr2_d(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let a = aux_int_to_uint8(v.aux_int)
        let x = v_0
        if not (a == 0) {
            break
        }
        v.copy_of(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_vushr4_s cmd/compile/internal/ssa.rewriteValueARM64_OpARM64VUSHR4S
function rewrite_value_arm64_op_arm64_vushr4_s(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let a = aux_int_to_uint8(v.aux_int)
        let x = v_0
        if not (a == 0) {
            break
        }
        v.copy_of(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_vushr8_h cmd/compile/internal/ssa.rewriteValueARM64_OpARM64VUSHR8H
function rewrite_value_arm64_op_arm64_vushr8_h(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let a = aux_int_to_uint8(v.aux_int)
        let x = v_0
        if not (a == 0) {
            break
        }
        v.copy_of(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_vuxtl16_b cmd/compile/internal/ssa.rewriteValueARM64_OpARM64VUXTL16B
function rewrite_value_arm64_op_arm64_vuxtl16_b(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP_ARM64_VDUP_DEXTR or aux_int_to_uint8(v_0.aux_int) != 1 {
            break
        }
        let x = v_0.args[0]
        v.reset(OP_ARM64_VUXTL2_16_B)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_vuxtl4_s cmd/compile/internal/ssa.rewriteValueARM64_OpARM64VUXTL4S
function rewrite_value_arm64_op_arm64_vuxtl4_s(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP_ARM64_VDUP_DEXTR or aux_int_to_uint8(v_0.aux_int) != 1 {
            break
        }
        let x = v_0.args[0]
        v.reset(OP_ARM64_VUXTL2_4_S)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_vuxtl8_h cmd/compile/internal/ssa.rewriteValueARM64_OpARM64VUXTL8H
function rewrite_value_arm64_op_arm64_vuxtl8_h(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP_ARM64_VDUP_DEXTR or aux_int_to_uint8(v_0.aux_int) != 1 {
            break
        }
        let x = v_0.args[0]
        v.reset(OP_ARM64_VUXTL2_8_H)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_xor cmd/compile/internal/ssa.rewriteValueARM64_OpARM64XOR
function rewrite_value_arm64_op_arm64_xor(mutable v: &Value) -> boolean {
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                if v_1.op != OP_ARM64_MOV_DCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int64(v_1.aux_int)
                v.reset(OP_ARM64_XO_RCONST)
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
        v.reset(OP_ARM64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(0)
        return true
    }
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                if v_1.op != OP_ARM64_MVN {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let y = v_1.args[0]
                v.reset(OP_ARM64_EON)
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
                let x0 = v_0
                let x1 = v_1
                if x1.op != OP_ARM64_SL_LCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int64(x1.aux_int)
                let y = x1.args[0]
                if not clobber_if_dead(x1) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_ARM64_XO_RSHIFT_LL)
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
                let x0 = v_0
                let x1 = v_1
                if x1.op != OP_ARM64_SR_LCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int64(x1.aux_int)
                let y = x1.args[0]
                if not clobber_if_dead(x1) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_ARM64_XO_RSHIFT_RL)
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
                let x0 = v_0
                let x1 = v_1
                if x1.op != OP_ARM64_SR_ACONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int64(x1.aux_int)
                let y = x1.args[0]
                if not clobber_if_dead(x1) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_ARM64_XO_RSHIFT_RA)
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
                let x0 = v_0
                let x1 = v_1
                if x1.op != OP_ARM64_RO_RCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int64(x1.aux_int)
                let y = x1.args[0]
                if not clobber_if_dead(x1) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_ARM64_XO_RSHIFT_RO)
                v.aux_int = int64_to_aux_int(c)
                v.add_arg2(x0, y)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_xo_rconst cmd/compile/internal/ssa.rewriteValueARM64_OpARM64XORconst
function rewrite_value_arm64_op_arm64_xo_rconst(mutable v: &Value) -> boolean {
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
        v.reset(OP_ARM64_MVN)
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_MOV_DCONST {
            break
        }
        let d = aux_int_to_int64(v_0.aux_int)
        v.reset(OP_ARM64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(c ^ d)
        return true
    }
    loop {
        let c = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_XO_RCONST {
            break
        }
        let d = aux_int_to_int64(v_0.aux_int)
        let x = v_0.args[0]
        v.reset(OP_ARM64_XO_RCONST)
        v.aux_int = int64_to_aux_int(c ^ d)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_xo_rshift_ll cmd/compile/internal/ssa.rewriteValueARM64_OpARM64XORshiftLL
function rewrite_value_arm64_op_arm64_xo_rshift_ll(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let d = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let x = v_1
        v.reset(OP_ARM64_XO_RCONST)
        v.aux_int = int64_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_SL_LCONST, x.type)
        v0.aux_int = int64_to_aux_int(d)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    loop {
        let d = aux_int_to_int64(v.aux_int)
        let x = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        v.reset(OP_ARM64_XO_RCONST)
        v.aux_int = int64_to_aux_int(((c as uint64) << (d as uint64)) as int64)
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_SL_LCONST or aux_int_to_int64(v_0.aux_int) != c {
            break
        }
        let x = v_0.args[0]
        if x != v_1 {
            break
        }
        v.reset(OP_ARM64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(0)
        return true
    }
    loop {
        if v.type != typ.u_int16 or aux_int_to_int64(v.aux_int) != 8 or v_0.op != OP_ARM64_UBFX or v_0.type != typ.u_int16 or aux_int_to_arm64_bit_field(v_0.aux_int) != arm_bf_aux_int(8, 8) {
            break
        }
        let x = v_0.args[0]
        if x != v_1 {
            break
        }
        v.reset(OP_ARM64_REV16_W)
        v.add_arg(x)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 8 or v_0.op != OP_ARM64_UBFX or aux_int_to_arm64_bit_field(v_0.aux_int) != arm_bf_aux_int(8, 24) {
            break
        }
        let v_0_0 = v_0.args[0]
        if v_0_0.op != OP_ARM64_AN_DCONST {
            break
        }
        let c1 = aux_int_to_int64(v_0_0.aux_int)
        let x = v_0_0.args[0]
        if v_1.op != OP_ARM64_AN_DCONST {
            break
        }
        let c2 = aux_int_to_int64(v_1.aux_int)
        if x != v_1.args[0] or not (c1 as uint32 == 0xff00ff00 and c2 as uint32 == 0x00ff00ff) {
            break
        }
        v.reset(OP_ARM64_REV16_W)
        v.add_arg(x)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 8 or v_0.op != OP_ARM64_SR_LCONST or aux_int_to_int64(v_0.aux_int) != 8 {
            break
        }
        let v_0_0 = v_0.args[0]
        if v_0_0.op != OP_ARM64_AN_DCONST {
            break
        }
        let c1 = aux_int_to_int64(v_0_0.aux_int)
        let x = v_0_0.args[0]
        if v_1.op != OP_ARM64_AN_DCONST {
            break
        }
        let c2 = aux_int_to_int64(v_1.aux_int)
        if x != v_1.args[0] or not (c1 as uint64 == 0xff00ff00ff00ff00 and c2 as uint64 == 0x00ff00ff00ff00ff) {
            break
        }
        v.reset(OP_ARM64_REV16)
        v.add_arg(x)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 8 or v_0.op != OP_ARM64_SR_LCONST or aux_int_to_int64(v_0.aux_int) != 8 {
            break
        }
        let v_0_0 = v_0.args[0]
        if v_0_0.op != OP_ARM64_AN_DCONST {
            break
        }
        let c1 = aux_int_to_int64(v_0_0.aux_int)
        let x = v_0_0.args[0]
        if v_1.op != OP_ARM64_AN_DCONST {
            break
        }
        let c2 = aux_int_to_int64(v_1.aux_int)
        if x != v_1.args[0] or not (c1 as uint64 == 0xff00ff00 and c2 as uint64 == 0x00ff00ff) {
            break
        }
        v.reset(OP_ARM64_REV16)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_AN_DCONST, x.type)
        v0.aux_int = int64_to_aux_int(0xffffffff)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    loop {
        let c = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_SR_LCONST or aux_int_to_int64(v_0.aux_int) != 64 - c {
            break
        }
        let x = v_0.args[0]
        let x2 = v_1
        v.reset(OP_ARM64_EXT_RCONST)
        v.aux_int = int64_to_aux_int(64 - c)
        v.add_arg2(x2, x)
        return true
    }
    loop {
        let mutable t = v.type
        let c = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_UBFX {
            break
        }
        let bfc = aux_int_to_arm64_bit_field(v_0.aux_int)
        let x = v_0.args[0]
        let x2 = v_1
        if not (c < 32 and t.size() == 4 and bfc == arm_bf_aux_int(32 - c, c)) {
            break
        }
        v.reset(OP_ARM64_EXTR_WCONST)
        v.aux_int = int64_to_aux_int(32 - c)
        v.add_arg2(x2, x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_xo_rshift_ra cmd/compile/internal/ssa.rewriteValueARM64_OpARM64XORshiftRA
function rewrite_value_arm64_op_arm64_xo_rshift_ra(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let d = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let x = v_1
        v.reset(OP_ARM64_XO_RCONST)
        v.aux_int = int64_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_SR_ACONST, x.type)
        v0.aux_int = int64_to_aux_int(d)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    loop {
        let d = aux_int_to_int64(v.aux_int)
        let x = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        v.reset(OP_ARM64_XO_RCONST)
        v.aux_int = int64_to_aux_int(c >> (d as uint64))
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_SR_ACONST or aux_int_to_int64(v_0.aux_int) != c {
            break
        }
        let x = v_0.args[0]
        if x != v_1 {
            break
        }
        v.reset(OP_ARM64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(0)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_xo_rshift_rl cmd/compile/internal/ssa.rewriteValueARM64_OpARM64XORshiftRL
function rewrite_value_arm64_op_arm64_xo_rshift_rl(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let d = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let x = v_1
        v.reset(OP_ARM64_XO_RCONST)
        v.aux_int = int64_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_SR_LCONST, x.type)
        v0.aux_int = int64_to_aux_int(d)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    loop {
        let d = aux_int_to_int64(v.aux_int)
        let x = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        v.reset(OP_ARM64_XO_RCONST)
        v.aux_int = int64_to_aux_int(((c as uint64) >> (d as uint64)) as int64)
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_SR_LCONST or aux_int_to_int64(v_0.aux_int) != c {
            break
        }
        let x = v_0.args[0]
        if x != v_1 {
            break
        }
        v.reset(OP_ARM64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(0)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_arm64_xo_rshift_ro cmd/compile/internal/ssa.rewriteValueARM64_OpARM64XORshiftRO
function rewrite_value_arm64_op_arm64_xo_rshift_ro(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let d = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let x = v_1
        v.reset(OP_ARM64_XO_RCONST)
        v.aux_int = int64_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_RO_RCONST, x.type)
        v0.aux_int = int64_to_aux_int(d)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    loop {
        let d = aux_int_to_int64(v.aux_int)
        let x = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        v.reset(OP_ARM64_XO_RCONST)
        v.aux_int = int64_to_aux_int(rotate_right64(c, d))
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARM64_RO_RCONST or aux_int_to_int64(v_0.aux_int) != c {
            break
        }
        let x = v_0.args[0]
        if x != v_1 {
            break
        }
        v.reset(OP_ARM64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(0)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_addr cmd/compile/internal/ssa.rewriteValueARM64_OpAddr
function rewrite_value_arm64_op_addr(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let sym = aux_to_sym(v.aux)
        let base = v_0
        v.reset(OP_ARM64_MOV_DADDR)
        v.aux = sym_to_aux(sym)
        v.add_arg(base)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_avg64u cmd/compile/internal/ssa.rewriteValueARM64_OpAvg64u
function rewrite_value_arm64_op_avg64u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_ARM64_ADD)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_SR_LCONST, t)
        v0.aux_int = int64_to_aux_int(1)
        let mutable v1 = b.new_value0(v.pos, OP_ARM64_SUB, t)
        v1.add_arg2(x, y)
        v0.add_arg(v1)
        v.add_arg2(v0, y)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_bit_len16 cmd/compile/internal/ssa.rewriteValueARM64_OpBitLen16
function rewrite_value_arm64_op_bit_len16(mutable v: &Value) -> boolean {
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

//go:linkname rewrite_value_arm64_op_bit_len32 cmd/compile/internal/ssa.rewriteValueARM64_OpBitLen32
function rewrite_value_arm64_op_bit_len32(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        v.reset(OP_ARM64_SUB)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_MOV_DCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(32)
        let mutable v1 = b.new_value0(v.pos, OP_ARM64_CLZW, typ.int)
        v1.add_arg(x)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_bit_len64 cmd/compile/internal/ssa.rewriteValueARM64_OpBitLen64
function rewrite_value_arm64_op_bit_len64(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        v.reset(OP_ARM64_SUB)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_MOV_DCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(64)
        let mutable v1 = b.new_value0(v.pos, OP_ARM64_CLZ, typ.int)
        v1.add_arg(x)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_bit_len8 cmd/compile/internal/ssa.rewriteValueARM64_OpBitLen8
function rewrite_value_arm64_op_bit_len8(mutable v: &Value) -> boolean {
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

//go:linkname rewrite_value_arm64_op_bit_rev16 cmd/compile/internal/ssa.rewriteValueARM64_OpBitRev16
function rewrite_value_arm64_op_bit_rev16(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        v.reset(OP_ARM64_SR_LCONST)
        v.aux_int = int64_to_aux_int(48)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_RBIT, typ.u_int64)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_bit_rev8 cmd/compile/internal/ssa.rewriteValueARM64_OpBitRev8
function rewrite_value_arm64_op_bit_rev8(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        v.reset(OP_ARM64_SR_LCONST)
        v.aux_int = int64_to_aux_int(56)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_RBIT, typ.u_int64)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_cond_select cmd/compile/internal/ssa.rewriteValueARM64_OpCondSelect
function rewrite_value_arm64_op_cond_select(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        let boolval = v_2
        if not (flag_arg(boolval) != nil) {
            break
        }
        v.reset(OP_ARM64_CSEL)
        v.aux_int = op_to_aux_int(boolval.op)
        v.add_arg3(x, y, flag_arg(boolval))
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        let boolval = v_2
        if not (flag_arg(boolval) == nil) {
            break
        }
        v.reset(OP_ARM64_CSEL)
        v.aux_int = op_to_aux_int(OP_ARM64_NOT_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_TST_WCONST, types::type_flags)
        v0.aux_int = int32_to_aux_int(1)
        v0.add_arg(boolval)
        v.add_arg3(x, y, v0)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_const16 cmd/compile/internal/ssa.rewriteValueARM64_OpConst16
function rewrite_value_arm64_op_const16(mutable v: &Value) -> boolean {
    loop {
        let val = aux_int_to_int16(v.aux_int)
        v.reset(OP_ARM64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(val as int64)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_const32 cmd/compile/internal/ssa.rewriteValueARM64_OpConst32
function rewrite_value_arm64_op_const32(mutable v: &Value) -> boolean {
    loop {
        let val = aux_int_to_int32(v.aux_int)
        v.reset(OP_ARM64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(val as int64)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_const32_f cmd/compile/internal/ssa.rewriteValueARM64_OpConst32F
function rewrite_value_arm64_op_const32_f(mutable v: &Value) -> boolean {
    loop {
        let val = aux_int_to_float32(v.aux_int)
        v.reset(OP_ARM64_FMOV_SCONST)
        v.aux_int = float64_to_aux_int(val as float)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_const64 cmd/compile/internal/ssa.rewriteValueARM64_OpConst64
function rewrite_value_arm64_op_const64(mutable v: &Value) -> boolean {
    loop {
        let val = aux_int_to_int64(v.aux_int)
        v.reset(OP_ARM64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(val as int64)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_const64_f cmd/compile/internal/ssa.rewriteValueARM64_OpConst64F
function rewrite_value_arm64_op_const64_f(mutable v: &Value) -> boolean {
    loop {
        let val = aux_int_to_float64(v.aux_int)
        v.reset(OP_ARM64_FMOV_DCONST)
        v.aux_int = float64_to_aux_int(val as float)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_const8 cmd/compile/internal/ssa.rewriteValueARM64_OpConst8
function rewrite_value_arm64_op_const8(mutable v: &Value) -> boolean {
    loop {
        let val = aux_int_to_int8(v.aux_int)
        v.reset(OP_ARM64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(val as int64)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_const_bool cmd/compile/internal/ssa.rewriteValueARM64_OpConstBool
function rewrite_value_arm64_op_const_bool(mutable v: &Value) -> boolean {
    loop {
        let t = aux_int_to_bool(v.aux_int)
        v.reset(OP_ARM64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(b2i(t))
        return true
    }
}

//go:linkname rewrite_value_arm64_op_const_nil cmd/compile/internal/ssa.rewriteValueARM64_OpConstNil
function rewrite_value_arm64_op_const_nil(mutable v: &Value) -> boolean {
    loop {
        v.reset(OP_ARM64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(0)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_ctz16 cmd/compile/internal/ssa.rewriteValueARM64_OpCtz16
function rewrite_value_arm64_op_ctz16(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let x = v_0
        v.reset(OP_ARM64_CLZW)
        v.type = t
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_RBITW, typ.u_int32)
        let mutable v1 = b.new_value0(v.pos, OP_ARM64_O_RCONST, typ.u_int32)
        v1.aux_int = int64_to_aux_int(0x10000)
        v1.add_arg(x)
        v0.add_arg(v1)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_ctz32 cmd/compile/internal/ssa.rewriteValueARM64_OpCtz32
function rewrite_value_arm64_op_ctz32(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let t = v.type
        let x = v_0
        v.reset(OP_ARM64_CLZW)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_RBITW, t)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_ctz64 cmd/compile/internal/ssa.rewriteValueARM64_OpCtz64
function rewrite_value_arm64_op_ctz64(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let t = v.type
        let x = v_0
        v.reset(OP_ARM64_CLZ)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_RBIT, t)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_ctz8 cmd/compile/internal/ssa.rewriteValueARM64_OpCtz8
function rewrite_value_arm64_op_ctz8(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let x = v_0
        v.reset(OP_ARM64_CLZW)
        v.type = t
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_RBITW, typ.u_int32)
        let mutable v1 = b.new_value0(v.pos, OP_ARM64_O_RCONST, typ.u_int32)
        v1.aux_int = int64_to_aux_int(0x100)
        v1.add_arg(x)
        v0.add_arg(v1)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_div16 cmd/compile/internal/ssa.rewriteValueARM64_OpDiv16
function rewrite_value_arm64_op_div16(mutable v: &Value) -> boolean {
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
        v.reset(OP_ARM64_DIVW)
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT16TO32, typ.int32)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_SIGN_EXT16TO32, typ.int32)
        v1.add_arg(y)
        v.add_arg2(v0, v1)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_div16u cmd/compile/internal/ssa.rewriteValueARM64_OpDiv16u
function rewrite_value_arm64_op_div16u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARM64_UDIVW)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT16TO32, typ.u_int32)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT16TO32, typ.u_int32)
        v1.add_arg(y)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_div32 cmd/compile/internal/ssa.rewriteValueARM64_OpDiv32
function rewrite_value_arm64_op_div32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        if aux_int_to_bool(v.aux_int) != false {
            break
        }
        let x = v_0
        let y = v_1
        v.reset(OP_ARM64_DIVW)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_div64 cmd/compile/internal/ssa.rewriteValueARM64_OpDiv64
function rewrite_value_arm64_op_div64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        if aux_int_to_bool(v.aux_int) != false {
            break
        }
        let x = v_0
        let y = v_1
        v.reset(OP_ARM64_DIV)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_div8 cmd/compile/internal/ssa.rewriteValueARM64_OpDiv8
function rewrite_value_arm64_op_div8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARM64_DIVW)
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT8TO32, typ.int32)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_SIGN_EXT8TO32, typ.int32)
        v1.add_arg(y)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_div8u cmd/compile/internal/ssa.rewriteValueARM64_OpDiv8u
function rewrite_value_arm64_op_div8u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARM64_UDIVW)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT8TO32, typ.u_int32)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT8TO32, typ.u_int32)
        v1.add_arg(y)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_eq16 cmd/compile/internal/ssa.rewriteValueARM64_OpEq16
function rewrite_value_arm64_op_eq16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARM64_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_CMPW, types::type_flags)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT16TO32, typ.u_int32)
        v1.add_arg(x)
        let mutable v2 = b.new_value0(v.pos, OP_ZERO_EXT16TO32, typ.u_int32)
        v2.add_arg(y)
        v0.add_arg2(v1, v2)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_eq32 cmd/compile/internal/ssa.rewriteValueARM64_OpEq32
function rewrite_value_arm64_op_eq32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARM64_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_CMPW, types::type_flags)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_eq32_f cmd/compile/internal/ssa.rewriteValueARM64_OpEq32F
function rewrite_value_arm64_op_eq32_f(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARM64_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_FCMPS, types::type_flags)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_eq64 cmd/compile/internal/ssa.rewriteValueARM64_OpEq64
function rewrite_value_arm64_op_eq64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARM64_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_CMP, types::type_flags)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_eq64_f cmd/compile/internal/ssa.rewriteValueARM64_OpEq64F
function rewrite_value_arm64_op_eq64_f(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARM64_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_FCMPD, types::type_flags)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_eq8 cmd/compile/internal/ssa.rewriteValueARM64_OpEq8
function rewrite_value_arm64_op_eq8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARM64_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_CMPW, types::type_flags)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT8TO32, typ.u_int32)
        v1.add_arg(x)
        let mutable v2 = b.new_value0(v.pos, OP_ZERO_EXT8TO32, typ.u_int32)
        v2.add_arg(y)
        v0.add_arg2(v1, v2)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_eq_b cmd/compile/internal/ssa.rewriteValueARM64_OpEqB
function rewrite_value_arm64_op_eq_b(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARM64_XOR)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_MOV_DCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(1)
        let mutable v1 = b.new_value0(v.pos, OP_ARM64_XOR, typ.bool)
        v1.add_arg2(x, y)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_eq_ptr cmd/compile/internal/ssa.rewriteValueARM64_OpEqPtr
function rewrite_value_arm64_op_eq_ptr(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARM64_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_CMP, types::type_flags)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_fma cmd/compile/internal/ssa.rewriteValueARM64_OpFMA
function rewrite_value_arm64_op_fma(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        let y = v_1
        let z = v_2
        v.reset(OP_ARM64_FMADDD)
        v.add_arg3(z, x, y)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_hmul32 cmd/compile/internal/ssa.rewriteValueARM64_OpHmul32
function rewrite_value_arm64_op_hmul32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARM64_SR_ACONST)
        v.aux_int = int64_to_aux_int(32)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_MULL, typ.int64)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_hmul32u cmd/compile/internal/ssa.rewriteValueARM64_OpHmul32u
function rewrite_value_arm64_op_hmul32u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARM64_SR_ACONST)
        v.aux_int = int64_to_aux_int(32)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_UMULL, typ.u_int64)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_is_in_bounds cmd/compile/internal/ssa.rewriteValueARM64_OpIsInBounds
function rewrite_value_arm64_op_is_in_bounds(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let idx = v_0
        let len = v_1
        v.reset(OP_ARM64_LESS_THAN_U)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_CMP, types::type_flags)
        v0.add_arg2(idx, len)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_is_non_nil cmd/compile/internal/ssa.rewriteValueARM64_OpIsNonNil
function rewrite_value_arm64_op_is_non_nil(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let ptr = v_0
        v.reset(OP_ARM64_NOT_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_CM_PCONST, types::type_flags)
        v0.aux_int = int64_to_aux_int(0)
        v0.add_arg(ptr)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_is_slice_in_bounds cmd/compile/internal/ssa.rewriteValueARM64_OpIsSliceInBounds
function rewrite_value_arm64_op_is_slice_in_bounds(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let idx = v_0
        let len = v_1
        v.reset(OP_ARM64_LESS_EQUAL_U)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_CMP, types::type_flags)
        v0.add_arg2(idx, len)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_leq16 cmd/compile/internal/ssa.rewriteValueARM64_OpLeq16
function rewrite_value_arm64_op_leq16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARM64_LESS_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_CMPW, types::type_flags)
        let mutable v1 = b.new_value0(v.pos, OP_SIGN_EXT16TO32, typ.int32)
        v1.add_arg(x)
        let mutable v2 = b.new_value0(v.pos, OP_SIGN_EXT16TO32, typ.int32)
        v2.add_arg(y)
        v0.add_arg2(v1, v2)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_leq16_u cmd/compile/internal/ssa.rewriteValueARM64_OpLeq16U
function rewrite_value_arm64_op_leq16_u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let zero = v_1
        if zero.op != OP_ARM64_MOV_DCONST or aux_int_to_int64(zero.aux_int) != 0 {
            break
        }
        v.reset(OP_EQ16)
        v.add_arg2(x, zero)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_MOV_DCONST or aux_int_to_int64(v_0.aux_int) != 1 {
            break
        }
        let x = v_1
        v.reset(OP_NEQ16)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_MOV_DCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(0)
        v.add_arg2(v0, x)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARM64_LESS_EQUAL_U)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_CMPW, types::type_flags)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT16TO32, typ.u_int32)
        v1.add_arg(x)
        let mutable v2 = b.new_value0(v.pos, OP_ZERO_EXT16TO32, typ.u_int32)
        v2.add_arg(y)
        v0.add_arg2(v1, v2)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_leq32 cmd/compile/internal/ssa.rewriteValueARM64_OpLeq32
function rewrite_value_arm64_op_leq32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARM64_LESS_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_CMPW, types::type_flags)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_leq32_f cmd/compile/internal/ssa.rewriteValueARM64_OpLeq32F
function rewrite_value_arm64_op_leq32_f(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARM64_LESS_EQUAL_F)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_FCMPS, types::type_flags)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_leq32_u cmd/compile/internal/ssa.rewriteValueARM64_OpLeq32U
function rewrite_value_arm64_op_leq32_u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let zero = v_1
        if zero.op != OP_ARM64_MOV_DCONST or aux_int_to_int64(zero.aux_int) != 0 {
            break
        }
        v.reset(OP_EQ32)
        v.add_arg2(x, zero)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_MOV_DCONST or aux_int_to_int64(v_0.aux_int) != 1 {
            break
        }
        let x = v_1
        v.reset(OP_NEQ32)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_MOV_DCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(0)
        v.add_arg2(v0, x)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARM64_LESS_EQUAL_U)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_CMPW, types::type_flags)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_leq64 cmd/compile/internal/ssa.rewriteValueARM64_OpLeq64
function rewrite_value_arm64_op_leq64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARM64_LESS_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_CMP, types::type_flags)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_leq64_f cmd/compile/internal/ssa.rewriteValueARM64_OpLeq64F
function rewrite_value_arm64_op_leq64_f(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARM64_LESS_EQUAL_F)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_FCMPD, types::type_flags)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_leq64_u cmd/compile/internal/ssa.rewriteValueARM64_OpLeq64U
function rewrite_value_arm64_op_leq64_u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let zero = v_1
        if zero.op != OP_ARM64_MOV_DCONST or aux_int_to_int64(zero.aux_int) != 0 {
            break
        }
        v.reset(OP_EQ64)
        v.add_arg2(x, zero)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_MOV_DCONST or aux_int_to_int64(v_0.aux_int) != 1 {
            break
        }
        let x = v_1
        v.reset(OP_NEQ64)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_MOV_DCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(0)
        v.add_arg2(v0, x)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARM64_LESS_EQUAL_U)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_CMP, types::type_flags)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_leq8 cmd/compile/internal/ssa.rewriteValueARM64_OpLeq8
function rewrite_value_arm64_op_leq8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARM64_LESS_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_CMPW, types::type_flags)
        let mutable v1 = b.new_value0(v.pos, OP_SIGN_EXT8TO32, typ.int32)
        v1.add_arg(x)
        let mutable v2 = b.new_value0(v.pos, OP_SIGN_EXT8TO32, typ.int32)
        v2.add_arg(y)
        v0.add_arg2(v1, v2)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_leq8_u cmd/compile/internal/ssa.rewriteValueARM64_OpLeq8U
function rewrite_value_arm64_op_leq8_u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let zero = v_1
        if zero.op != OP_ARM64_MOV_DCONST or aux_int_to_int64(zero.aux_int) != 0 {
            break
        }
        v.reset(OP_EQ8)
        v.add_arg2(x, zero)
        return true
    }
    loop {
        if v_0.op != OP_ARM64_MOV_DCONST or aux_int_to_int64(v_0.aux_int) != 1 {
            break
        }
        let x = v_1
        v.reset(OP_NEQ8)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_MOV_DCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(0)
        v.add_arg2(v0, x)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARM64_LESS_EQUAL_U)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_CMPW, types::type_flags)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT8TO32, typ.u_int32)
        v1.add_arg(x)
        let mutable v2 = b.new_value0(v.pos, OP_ZERO_EXT8TO32, typ.u_int32)
        v2.add_arg(y)
        v0.add_arg2(v1, v2)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_less16 cmd/compile/internal/ssa.rewriteValueARM64_OpLess16
function rewrite_value_arm64_op_less16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARM64_LESS_THAN)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_CMPW, types::type_flags)
        let mutable v1 = b.new_value0(v.pos, OP_SIGN_EXT16TO32, typ.int32)
        v1.add_arg(x)
        let mutable v2 = b.new_value0(v.pos, OP_SIGN_EXT16TO32, typ.int32)
        v2.add_arg(y)
        v0.add_arg2(v1, v2)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_less16_u cmd/compile/internal/ssa.rewriteValueARM64_OpLess16U
function rewrite_value_arm64_op_less16_u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let zero = v_0
        if zero.op != OP_ARM64_MOV_DCONST or aux_int_to_int64(zero.aux_int) != 0 {
            break
        }
        let x = v_1
        v.reset(OP_NEQ16)
        v.add_arg2(zero, x)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_ARM64_MOV_DCONST or aux_int_to_int64(v_1.aux_int) != 1 {
            break
        }
        v.reset(OP_EQ16)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_MOV_DCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(0)
        v.add_arg2(x, v0)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARM64_LESS_THAN_U)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_CMPW, types::type_flags)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT16TO32, typ.u_int32)
        v1.add_arg(x)
        let mutable v2 = b.new_value0(v.pos, OP_ZERO_EXT16TO32, typ.u_int32)
        v2.add_arg(y)
        v0.add_arg2(v1, v2)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_less32 cmd/compile/internal/ssa.rewriteValueARM64_OpLess32
function rewrite_value_arm64_op_less32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARM64_LESS_THAN)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_CMPW, types::type_flags)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_less32_f cmd/compile/internal/ssa.rewriteValueARM64_OpLess32F
function rewrite_value_arm64_op_less32_f(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARM64_LESS_THAN_F)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_FCMPS, types::type_flags)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_less32_u cmd/compile/internal/ssa.rewriteValueARM64_OpLess32U
function rewrite_value_arm64_op_less32_u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let zero = v_0
        if zero.op != OP_ARM64_MOV_DCONST or aux_int_to_int64(zero.aux_int) != 0 {
            break
        }
        let x = v_1
        v.reset(OP_NEQ32)
        v.add_arg2(zero, x)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_ARM64_MOV_DCONST or aux_int_to_int64(v_1.aux_int) != 1 {
            break
        }
        v.reset(OP_EQ32)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_MOV_DCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(0)
        v.add_arg2(x, v0)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARM64_LESS_THAN_U)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_CMPW, types::type_flags)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_less64 cmd/compile/internal/ssa.rewriteValueARM64_OpLess64
function rewrite_value_arm64_op_less64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARM64_LESS_THAN)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_CMP, types::type_flags)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_less64_f cmd/compile/internal/ssa.rewriteValueARM64_OpLess64F
function rewrite_value_arm64_op_less64_f(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARM64_LESS_THAN_F)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_FCMPD, types::type_flags)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_less64_u cmd/compile/internal/ssa.rewriteValueARM64_OpLess64U
function rewrite_value_arm64_op_less64_u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let zero = v_0
        if zero.op != OP_ARM64_MOV_DCONST or aux_int_to_int64(zero.aux_int) != 0 {
            break
        }
        let x = v_1
        v.reset(OP_NEQ64)
        v.add_arg2(zero, x)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_ARM64_MOV_DCONST or aux_int_to_int64(v_1.aux_int) != 1 {
            break
        }
        v.reset(OP_EQ64)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_MOV_DCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(0)
        v.add_arg2(x, v0)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARM64_LESS_THAN_U)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_CMP, types::type_flags)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_less8 cmd/compile/internal/ssa.rewriteValueARM64_OpLess8
function rewrite_value_arm64_op_less8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARM64_LESS_THAN)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_CMPW, types::type_flags)
        let mutable v1 = b.new_value0(v.pos, OP_SIGN_EXT8TO32, typ.int32)
        v1.add_arg(x)
        let mutable v2 = b.new_value0(v.pos, OP_SIGN_EXT8TO32, typ.int32)
        v2.add_arg(y)
        v0.add_arg2(v1, v2)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_less8_u cmd/compile/internal/ssa.rewriteValueARM64_OpLess8U
function rewrite_value_arm64_op_less8_u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let zero = v_0
        if zero.op != OP_ARM64_MOV_DCONST or aux_int_to_int64(zero.aux_int) != 0 {
            break
        }
        let x = v_1
        v.reset(OP_NEQ8)
        v.add_arg2(zero, x)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_ARM64_MOV_DCONST or aux_int_to_int64(v_1.aux_int) != 1 {
            break
        }
        v.reset(OP_EQ8)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_MOV_DCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(0)
        v.add_arg2(x, v0)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARM64_LESS_THAN_U)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_CMPW, types::type_flags)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT8TO32, typ.u_int32)
        v1.add_arg(x)
        let mutable v2 = b.new_value0(v.pos, OP_ZERO_EXT8TO32, typ.u_int32)
        v2.add_arg(y)
        v0.add_arg2(v1, v2)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_load cmd/compile/internal/ssa.rewriteValueARM64_OpLoad
function rewrite_value_arm64_op_load(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let mutable t = v.type
        let ptr = v_0
        let mem = v_1
        if not t.is_boolean() {
            break
        }
        v.reset(OP_ARM64_MOVB_ULOAD)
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
        v.reset(OP_ARM64_MOV_BLOAD)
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
        v.reset(OP_ARM64_MOVB_ULOAD)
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
        v.reset(OP_ARM64_MOV_HLOAD)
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
        v.reset(OP_ARM64_MOVH_ULOAD)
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
        v.reset(OP_ARM64_MOV_WLOAD)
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
        v.reset(OP_ARM64_MOVW_ULOAD)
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
        v.reset(OP_ARM64_MOV_DLOAD)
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
        v.reset(OP_ARM64_FMOV_SLOAD)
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
        v.reset(OP_ARM64_FMOV_DLOAD)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let mutable t = v.type
        let ptr = v_0
        let mem = v_1
        if not (t.size() == 16) {
            break
        }
        v.reset(OP_ARM64_FMOV_QLOAD)
        v.add_arg2(ptr, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_local_addr cmd/compile/internal/ssa.rewriteValueARM64_OpLocalAddr
function rewrite_value_arm64_op_local_addr(mutable v: &Value) -> boolean {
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
        v.reset(OP_ARM64_MOV_DADDR)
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
        v.reset(OP_ARM64_MOV_DADDR)
        v.aux = sym_to_aux(sym)
        v.add_arg(base)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_lsh64x16 cmd/compile/internal/ssa.rewriteValueARM64_OpLsh64x16
function rewrite_value_arm64_op_lsh64x16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP_ARM64_SLL)
        v.type = t
        v.add_arg2(x, y)
        return true
    }
    loop {
        let t = v.type
        let bounded = aux_int_to_bool(v.aux_int)
        let x = v_0
        let y = v_1
        if not (not shift_is_bounded(v)) {
            break
        }
        v.reset(OP_LSH64X32)
        v.type = t
        v.aux_int = bool_to_aux_int(bounded)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT16TO32, typ.u_int32)
        v0.add_arg(y)
        v.add_arg2(x, v0)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_lsh64x32 cmd/compile/internal/ssa.rewriteValueARM64_OpLsh64x32
function rewrite_value_arm64_op_lsh64x32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP_ARM64_SLL)
        v.type = t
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
        v.reset(OP_ARM64_CSEL)
        v.aux_int = op_to_aux_int(OP_ARM64_LESS_THAN_U)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_SLL, t)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_CONST64, t)
        v1.aux_int = int64_to_aux_int(0)
        let mutable v2 = b.new_value0(v.pos, OP_ARM64_CMP_WCONST, types::type_flags)
        v2.aux_int = int32_to_aux_int(64)
        v2.add_arg(y)
        v.add_arg3(v0, v1, v2)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_lsh64x64 cmd/compile/internal/ssa.rewriteValueARM64_OpLsh64x64
function rewrite_value_arm64_op_lsh64x64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP_ARM64_SLL)
        v.type = t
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
        v.reset(OP_ARM64_CSEL)
        v.aux_int = op_to_aux_int(OP_ARM64_LESS_THAN_U)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_SLL, t)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_CONST64, t)
        v1.aux_int = int64_to_aux_int(0)
        let mutable v2 = b.new_value0(v.pos, OP_ARM64_CM_PCONST, types::type_flags)
        v2.aux_int = int64_to_aux_int(64)
        v2.add_arg(y)
        v.add_arg3(v0, v1, v2)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_lsh64x8 cmd/compile/internal/ssa.rewriteValueARM64_OpLsh64x8
function rewrite_value_arm64_op_lsh64x8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP_ARM64_SLL)
        v.type = t
        v.add_arg2(x, y)
        return true
    }
    loop {
        let t = v.type
        let bounded = aux_int_to_bool(v.aux_int)
        let x = v_0
        let y = v_1
        if not (not shift_is_bounded(v)) {
            break
        }
        v.reset(OP_LSH64X32)
        v.type = t
        v.aux_int = bool_to_aux_int(bounded)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT8TO32, typ.u_int32)
        v0.add_arg(y)
        v.add_arg2(x, v0)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_mod16 cmd/compile/internal/ssa.rewriteValueARM64_OpMod16
function rewrite_value_arm64_op_mod16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARM64_MODW)
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT16TO32, typ.int32)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_SIGN_EXT16TO32, typ.int32)
        v1.add_arg(y)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_mod16u cmd/compile/internal/ssa.rewriteValueARM64_OpMod16u
function rewrite_value_arm64_op_mod16u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARM64_UMODW)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT16TO32, typ.u_int32)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT16TO32, typ.u_int32)
        v1.add_arg(y)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_mod32 cmd/compile/internal/ssa.rewriteValueARM64_OpMod32
function rewrite_value_arm64_op_mod32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARM64_MODW)
        v.add_arg2(x, y)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_mod64 cmd/compile/internal/ssa.rewriteValueARM64_OpMod64
function rewrite_value_arm64_op_mod64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARM64_MOD)
        v.add_arg2(x, y)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_mod8 cmd/compile/internal/ssa.rewriteValueARM64_OpMod8
function rewrite_value_arm64_op_mod8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARM64_MODW)
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT8TO32, typ.int32)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_SIGN_EXT8TO32, typ.int32)
        v1.add_arg(y)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_mod8u cmd/compile/internal/ssa.rewriteValueARM64_OpMod8u
function rewrite_value_arm64_op_mod8u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARM64_UMODW)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT8TO32, typ.u_int32)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT8TO32, typ.u_int32)
        v1.add_arg(y)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_move cmd/compile/internal/ssa.rewriteValueARM64_OpMove
function rewrite_value_arm64_op_move(mutable v: &Value) -> boolean {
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
        v.reset(OP_ARM64_MOV_BSTORE)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_MOVB_ULOAD, typ.u_int8)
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
        v.reset(OP_ARM64_MOV_HSTORE)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_MOVH_ULOAD, typ.u_int16)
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
        v.reset(OP_ARM64_MOV_BSTORE)
        v.aux_int = int32_to_aux_int(2)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_MOVB_ULOAD, typ.u_int8)
        v0.aux_int = int32_to_aux_int(2)
        v0.add_arg2(src, mem)
        let mutable v1 = b.new_value0(v.pos, OP_ARM64_MOV_HSTORE, types::type_mem)
        let mutable v2 = b.new_value0(v.pos, OP_ARM64_MOVH_ULOAD, typ.u_int16)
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
        v.reset(OP_ARM64_MOV_WSTORE)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_MOVW_ULOAD, typ.u_int32)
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
        v.reset(OP_ARM64_MOV_BSTORE)
        v.aux_int = int32_to_aux_int(4)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_MOVB_ULOAD, typ.u_int8)
        v0.aux_int = int32_to_aux_int(4)
        v0.add_arg2(src, mem)
        let mutable v1 = b.new_value0(v.pos, OP_ARM64_MOV_WSTORE, types::type_mem)
        let mutable v2 = b.new_value0(v.pos, OP_ARM64_MOVW_ULOAD, typ.u_int32)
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
        v.reset(OP_ARM64_MOV_HSTORE)
        v.aux_int = int32_to_aux_int(4)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_MOVH_ULOAD, typ.u_int16)
        v0.aux_int = int32_to_aux_int(4)
        v0.add_arg2(src, mem)
        let mutable v1 = b.new_value0(v.pos, OP_ARM64_MOV_WSTORE, types::type_mem)
        let mutable v2 = b.new_value0(v.pos, OP_ARM64_MOVW_ULOAD, typ.u_int32)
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
        v.reset(OP_ARM64_MOV_WSTORE)
        v.aux_int = int32_to_aux_int(3)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_MOVW_ULOAD, typ.u_int32)
        v0.aux_int = int32_to_aux_int(3)
        v0.add_arg2(src, mem)
        let mutable v1 = b.new_value0(v.pos, OP_ARM64_MOV_WSTORE, types::type_mem)
        let mutable v2 = b.new_value0(v.pos, OP_ARM64_MOVW_ULOAD, typ.u_int32)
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
        v.reset(OP_ARM64_MOV_DSTORE)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_MOV_DLOAD, typ.u_int64)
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
        v.reset(OP_ARM64_MOV_BSTORE)
        v.aux_int = int32_to_aux_int(8)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_MOVB_ULOAD, typ.u_int8)
        v0.aux_int = int32_to_aux_int(8)
        v0.add_arg2(src, mem)
        let mutable v1 = b.new_value0(v.pos, OP_ARM64_MOV_DSTORE, types::type_mem)
        let mutable v2 = b.new_value0(v.pos, OP_ARM64_MOV_DLOAD, typ.u_int64)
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
        v.reset(OP_ARM64_MOV_HSTORE)
        v.aux_int = int32_to_aux_int(8)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_MOVH_ULOAD, typ.u_int16)
        v0.aux_int = int32_to_aux_int(8)
        v0.add_arg2(src, mem)
        let mutable v1 = b.new_value0(v.pos, OP_ARM64_MOV_DSTORE, types::type_mem)
        let mutable v2 = b.new_value0(v.pos, OP_ARM64_MOV_DLOAD, typ.u_int64)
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
        v.reset(OP_ARM64_MOV_DSTORE)
        v.aux_int = int32_to_aux_int(3)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_MOV_DLOAD, typ.u_int64)
        v0.aux_int = int32_to_aux_int(3)
        v0.add_arg2(src, mem)
        let mutable v1 = b.new_value0(v.pos, OP_ARM64_MOV_DSTORE, types::type_mem)
        let mutable v2 = b.new_value0(v.pos, OP_ARM64_MOV_DLOAD, typ.u_int64)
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
        v.reset(OP_ARM64_MOV_WSTORE)
        v.aux_int = int32_to_aux_int(8)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_MOVW_ULOAD, typ.u_int32)
        v0.aux_int = int32_to_aux_int(8)
        v0.add_arg2(src, mem)
        let mutable v1 = b.new_value0(v.pos, OP_ARM64_MOV_DSTORE, types::type_mem)
        let mutable v2 = b.new_value0(v.pos, OP_ARM64_MOV_DLOAD, typ.u_int64)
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
        v.reset(OP_ARM64_MOV_DSTORE)
        v.aux_int = int32_to_aux_int(5)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_MOV_DLOAD, typ.u_int64)
        v0.aux_int = int32_to_aux_int(5)
        v0.add_arg2(src, mem)
        let mutable v1 = b.new_value0(v.pos, OP_ARM64_MOV_DSTORE, types::type_mem)
        let mutable v2 = b.new_value0(v.pos, OP_ARM64_MOV_DLOAD, typ.u_int64)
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
        v.reset(OP_ARM64_MOV_DSTORE)
        v.aux_int = int32_to_aux_int(6)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_MOV_DLOAD, typ.u_int64)
        v0.aux_int = int32_to_aux_int(6)
        v0.add_arg2(src, mem)
        let mutable v1 = b.new_value0(v.pos, OP_ARM64_MOV_DSTORE, types::type_mem)
        let mutable v2 = b.new_value0(v.pos, OP_ARM64_MOV_DLOAD, typ.u_int64)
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
        v.reset(OP_ARM64_MOV_DSTORE)
        v.aux_int = int32_to_aux_int(7)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_MOV_DLOAD, typ.u_int64)
        v0.aux_int = int32_to_aux_int(7)
        v0.add_arg2(src, mem)
        let mutable v1 = b.new_value0(v.pos, OP_ARM64_MOV_DSTORE, types::type_mem)
        let mutable v2 = b.new_value0(v.pos, OP_ARM64_MOV_DLOAD, typ.u_int64)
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
        v.reset(OP_ARM64_FMOV_QSTORE)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_FMOV_QLOAD, typ.vec128)
        v0.add_arg2(src, mem)
        v.add_arg3(dst, v0, mem)
        return true
    }
    loop {
        let s = aux_int_to_int64(v.aux_int)
        let dst = v_0
        let src = v_1
        let mem = v_2
        if not (s > 16 and s <= 24) {
            break
        }
        v.reset(OP_ARM64_MOV_DSTORE)
        v.aux_int = int32_to_aux_int((s - 8) as int32)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_MOV_DLOAD, typ.u_int64)
        v0.aux_int = int32_to_aux_int((s - 8) as int32)
        v0.add_arg2(src, mem)
        let mutable v1 = b.new_value0(v.pos, OP_ARM64_FMOV_QSTORE, types::type_mem)
        let mutable v2 = b.new_value0(v.pos, OP_ARM64_FMOV_QLOAD, typ.vec128)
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
        if not (s > 24 and s < 32) {
            break
        }
        v.reset(OP_ARM64_FMOV_QSTORE)
        v.aux_int = int32_to_aux_int((s - 16) as int32)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_FMOV_QLOAD, typ.vec128)
        v0.aux_int = int32_to_aux_int((s - 16) as int32)
        v0.add_arg2(src, mem)
        let mutable v1 = b.new_value0(v.pos, OP_ARM64_FMOV_QSTORE, types::type_mem)
        let mutable v2 = b.new_value0(v.pos, OP_ARM64_FMOV_QLOAD, typ.vec128)
        v2.add_arg2(src, mem)
        v1.add_arg3(dst, v2, mem)
        v.add_arg3(dst, v0, v1)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 32 {
            break
        }
        let dst = v_0
        let src = v_1
        let mem = v_2
        v.reset(OP_ARM64_FSTPQ)
        let mutable v0 = b.new_value0(v.pos, OP_SELECT0, typ.vec128)
        let mutable v1 = b.new_value0(v.pos, OP_ARM64_FLDPQ, types::new_tuple(typ.vec128, typ.vec128))
        v1.add_arg2(src, mem)
        v0.add_arg(v1)
        let mutable v2 = b.new_value0(v.pos, OP_SELECT1, typ.vec128)
        v2.add_arg(v1)
        v.add_arg4(dst, v0, v2, mem)
        return true
    }
    loop {
        let s = aux_int_to_int64(v.aux_int)
        let dst = v_0
        let src = v_1
        let mem = v_2
        if not (s > 32 and s <= 40) {
            break
        }
        v.reset(OP_ARM64_MOV_DSTORE)
        v.aux_int = int32_to_aux_int((s - 8) as int32)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_MOV_DLOAD, typ.u_int64)
        v0.aux_int = int32_to_aux_int((s - 8) as int32)
        v0.add_arg2(src, mem)
        let mutable v1 = b.new_value0(v.pos, OP_ARM64_FSTPQ, types::type_mem)
        let mutable v2 = b.new_value0(v.pos, OP_SELECT0, typ.vec128)
        let mutable v3 = b.new_value0(v.pos, OP_ARM64_FLDPQ, types::new_tuple(typ.vec128, typ.vec128))
        v3.add_arg2(src, mem)
        v2.add_arg(v3)
        let mutable v4 = b.new_value0(v.pos, OP_SELECT1, typ.vec128)
        v4.add_arg(v3)
        v1.add_arg4(dst, v2, v4, mem)
        v.add_arg3(dst, v0, v1)
        return true
    }
    loop {
        let s = aux_int_to_int64(v.aux_int)
        let dst = v_0
        let src = v_1
        let mem = v_2
        if not (s > 40 and s <= 48) {
            break
        }
        v.reset(OP_ARM64_FMOV_QSTORE)
        v.aux_int = int32_to_aux_int((s - 16) as int32)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_FMOV_QLOAD, typ.vec128)
        v0.aux_int = int32_to_aux_int((s - 16) as int32)
        v0.add_arg2(src, mem)
        let mutable v1 = b.new_value0(v.pos, OP_ARM64_FSTPQ, types::type_mem)
        let mutable v2 = b.new_value0(v.pos, OP_SELECT0, typ.vec128)
        let mutable v3 = b.new_value0(v.pos, OP_ARM64_FLDPQ, types::new_tuple(typ.vec128, typ.vec128))
        v3.add_arg2(src, mem)
        v2.add_arg(v3)
        let mutable v4 = b.new_value0(v.pos, OP_SELECT1, typ.vec128)
        v4.add_arg(v3)
        v1.add_arg4(dst, v2, v4, mem)
        v.add_arg3(dst, v0, v1)
        return true
    }
    loop {
        let s = aux_int_to_int64(v.aux_int)
        let dst = v_0
        let src = v_1
        let mem = v_2
        if not (s > 48 and s <= 64) {
            break
        }
        v.reset(OP_ARM64_FSTPQ)
        v.aux_int = int32_to_aux_int((s - 32) as int32)
        let mutable v0 = b.new_value0(v.pos, OP_SELECT0, typ.vec128)
        let mutable v1 = b.new_value0(v.pos, OP_ARM64_FLDPQ, types::new_tuple(typ.vec128, typ.vec128))
        v1.aux_int = int32_to_aux_int((s - 32) as int32)
        v1.add_arg2(src, mem)
        v0.add_arg(v1)
        let mutable v2 = b.new_value0(v.pos, OP_SELECT1, typ.vec128)
        v2.add_arg(v1)
        let mutable v3 = b.new_value0(v.pos, OP_ARM64_FSTPQ, types::type_mem)
        let mutable v4 = b.new_value0(v.pos, OP_SELECT0, typ.vec128)
        let mutable v5 = b.new_value0(v.pos, OP_ARM64_FLDPQ, types::new_tuple(typ.vec128, typ.vec128))
        v5.add_arg2(src, mem)
        v4.add_arg(v5)
        let mutable v6 = b.new_value0(v.pos, OP_SELECT1, typ.vec128)
        v6.add_arg(v5)
        v3.add_arg4(dst, v4, v6, mem)
        v.add_arg4(dst, v0, v2, v3)
        return true
    }
    loop {
        let s = aux_int_to_int64(v.aux_int)
        let dst = v_0
        let src = v_1
        let mem = v_2
        if not (s > 64 and s < 192 and log_large_copy_inner(v, s)) {
            break
        }
        v.reset(OP_ARM64_LOWERED_MOVE)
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
        v.reset(OP_ARM64_LOWERED_MOVE_LOOP)
        v.aux_int = int64_to_aux_int(s)
        v.add_arg3(dst, src, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_mul_add_float32x4 cmd/compile/internal/ssa.rewriteValueARM64_OpMulAddFloat32x4
function rewrite_value_arm64_op_mul_add_float32x4(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        let y = v_1
        let z = v_2
        v.reset(OP_ARM64_VFMLA4_S)
        v.add_arg3(z, x, y)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_mul_add_float64x2 cmd/compile/internal/ssa.rewriteValueARM64_OpMulAddFloat64x2
function rewrite_value_arm64_op_mul_add_float64x2(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        let y = v_1
        let z = v_2
        v.reset(OP_ARM64_VFMLA2_D)
        v.add_arg3(z, x, y)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_mul_add_int16x8 cmd/compile/internal/ssa.rewriteValueARM64_OpMulAddInt16x8
function rewrite_value_arm64_op_mul_add_int16x8(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        let y = v_1
        let z = v_2
        v.reset(OP_ARM64_VMLA8_H)
        v.add_arg3(z, x, y)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_mul_add_int32x4 cmd/compile/internal/ssa.rewriteValueARM64_OpMulAddInt32x4
function rewrite_value_arm64_op_mul_add_int32x4(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        let y = v_1
        let z = v_2
        v.reset(OP_ARM64_VMLA4_S)
        v.add_arg3(z, x, y)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_mul_add_int8x16 cmd/compile/internal/ssa.rewriteValueARM64_OpMulAddInt8x16
function rewrite_value_arm64_op_mul_add_int8x16(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        let y = v_1
        let z = v_2
        v.reset(OP_ARM64_VMLA16_B)
        v.add_arg3(z, x, y)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_mul_add_uint16x8 cmd/compile/internal/ssa.rewriteValueARM64_OpMulAddUint16x8
function rewrite_value_arm64_op_mul_add_uint16x8(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        let y = v_1
        let z = v_2
        v.reset(OP_ARM64_VMLA8_H)
        v.add_arg3(z, x, y)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_mul_add_uint32x4 cmd/compile/internal/ssa.rewriteValueARM64_OpMulAddUint32x4
function rewrite_value_arm64_op_mul_add_uint32x4(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        let y = v_1
        let z = v_2
        v.reset(OP_ARM64_VMLA4_S)
        v.add_arg3(z, x, y)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_mul_add_uint8x16 cmd/compile/internal/ssa.rewriteValueARM64_OpMulAddUint8x16
function rewrite_value_arm64_op_mul_add_uint8x16(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        let y = v_1
        let z = v_2
        v.reset(OP_ARM64_VMLA16_B)
        v.add_arg3(z, x, y)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_neq16 cmd/compile/internal/ssa.rewriteValueARM64_OpNeq16
function rewrite_value_arm64_op_neq16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARM64_NOT_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_CMPW, types::type_flags)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT16TO32, typ.u_int32)
        v1.add_arg(x)
        let mutable v2 = b.new_value0(v.pos, OP_ZERO_EXT16TO32, typ.u_int32)
        v2.add_arg(y)
        v0.add_arg2(v1, v2)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_neq32 cmd/compile/internal/ssa.rewriteValueARM64_OpNeq32
function rewrite_value_arm64_op_neq32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARM64_NOT_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_CMPW, types::type_flags)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_neq32_f cmd/compile/internal/ssa.rewriteValueARM64_OpNeq32F
function rewrite_value_arm64_op_neq32_f(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARM64_NOT_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_FCMPS, types::type_flags)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_neq64 cmd/compile/internal/ssa.rewriteValueARM64_OpNeq64
function rewrite_value_arm64_op_neq64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARM64_NOT_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_CMP, types::type_flags)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_neq64_f cmd/compile/internal/ssa.rewriteValueARM64_OpNeq64F
function rewrite_value_arm64_op_neq64_f(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARM64_NOT_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_FCMPD, types::type_flags)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_neq8 cmd/compile/internal/ssa.rewriteValueARM64_OpNeq8
function rewrite_value_arm64_op_neq8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARM64_NOT_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_CMPW, types::type_flags)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT8TO32, typ.u_int32)
        v1.add_arg(x)
        let mutable v2 = b.new_value0(v.pos, OP_ZERO_EXT8TO32, typ.u_int32)
        v2.add_arg(y)
        v0.add_arg2(v1, v2)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_neq_ptr cmd/compile/internal/ssa.rewriteValueARM64_OpNeqPtr
function rewrite_value_arm64_op_neq_ptr(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARM64_NOT_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_CMP, types::type_flags)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_not cmd/compile/internal/ssa.rewriteValueARM64_OpNot
function rewrite_value_arm64_op_not(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        v.reset(OP_ARM64_XOR)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_MOV_DCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(1)
        v.add_arg2(v0, x)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_off_ptr cmd/compile/internal/ssa.rewriteValueARM64_OpOffPtr
function rewrite_value_arm64_op_off_ptr(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let off = aux_int_to_int64(v.aux_int)
        let ptr = v_0
        if ptr.op != OP_SP or not is32_bit(off) {
            break
        }
        v.reset(OP_ARM64_MOV_DADDR)
        v.aux_int = int32_to_aux_int(off as int32)
        v.add_arg(ptr)
        return true
    }
    loop {
        let off = aux_int_to_int64(v.aux_int)
        let ptr = v_0
        v.reset(OP_ARM64_AD_DCONST)
        v.aux_int = int64_to_aux_int(off)
        v.add_arg(ptr)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_pop_count16 cmd/compile/internal/ssa.rewriteValueARM64_OpPopCount16
function rewrite_value_arm64_op_pop_count16(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let x = v_0
        v.reset(OP_ARM64_FMOV_DFPGP)
        v.type = t
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_VUADDLV, typ.float64)
        let mutable v1 = b.new_value0(v.pos, OP_ARM64_VCNT, typ.float64)
        let mutable v2 = b.new_value0(v.pos, OP_ARM64_FMOV_DGPFP, typ.float64)
        let mutable v3 = b.new_value0(v.pos, OP_ZERO_EXT16TO64, typ.u_int64)
        v3.add_arg(x)
        v2.add_arg(v3)
        v1.add_arg(v2)
        v0.add_arg(v1)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_pop_count32 cmd/compile/internal/ssa.rewriteValueARM64_OpPopCount32
function rewrite_value_arm64_op_pop_count32(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let x = v_0
        v.reset(OP_ARM64_FMOV_DFPGP)
        v.type = t
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_VUADDLV, typ.float64)
        let mutable v1 = b.new_value0(v.pos, OP_ARM64_VCNT, typ.float64)
        let mutable v2 = b.new_value0(v.pos, OP_ARM64_FMOV_DGPFP, typ.float64)
        let mutable v3 = b.new_value0(v.pos, OP_ZERO_EXT32TO64, typ.u_int64)
        v3.add_arg(x)
        v2.add_arg(v3)
        v1.add_arg(v2)
        v0.add_arg(v1)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_pop_count64 cmd/compile/internal/ssa.rewriteValueARM64_OpPopCount64
function rewrite_value_arm64_op_pop_count64(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let x = v_0
        v.reset(OP_ARM64_FMOV_DFPGP)
        v.type = t
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_VUADDLV, typ.float64)
        let mutable v1 = b.new_value0(v.pos, OP_ARM64_VCNT, typ.float64)
        let mutable v2 = b.new_value0(v.pos, OP_ARM64_FMOV_DGPFP, typ.float64)
        v2.add_arg(x)
        v1.add_arg(v2)
        v0.add_arg(v1)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_prefetch_cache cmd/compile/internal/ssa.rewriteValueARM64_OpPrefetchCache
function rewrite_value_arm64_op_prefetch_cache(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let addr = v_0
        let mem = v_1
        v.reset(OP_ARM64_PRFM)
        v.aux_int = int64_to_aux_int(0)
        v.add_arg2(addr, mem)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_prefetch_cache_streamed cmd/compile/internal/ssa.rewriteValueARM64_OpPrefetchCacheStreamed
function rewrite_value_arm64_op_prefetch_cache_streamed(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let addr = v_0
        let mem = v_1
        v.reset(OP_ARM64_PRFM)
        v.aux_int = int64_to_aux_int(1)
        v.add_arg2(addr, mem)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_pub_barrier cmd/compile/internal/ssa.rewriteValueARM64_OpPubBarrier
function rewrite_value_arm64_op_pub_barrier(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let mem = v_0
        v.reset(OP_ARM64_DMB)
        v.aux_int = int64_to_aux_int(0xe)
        v.add_arg(mem)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_rotate_left16 cmd/compile/internal/ssa.rewriteValueARM64_OpRotateLeft16
function rewrite_value_arm64_op_rotate_left16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let x = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        v.reset(OP_OR16)
        let mutable v0 = b.new_value0(v.pos, OP_LSH16X64, t)
        let mutable v1 = b.new_value0(v.pos, OP_ARM64_MOV_DCONST, typ.u_int64)
        v1.aux_int = int64_to_aux_int(c & 15)
        v0.add_arg2(x, v1)
        let mutable v2 = b.new_value0(v.pos, OP_RSH16_UX64, t)
        let mutable v3 = b.new_value0(v.pos, OP_ARM64_MOV_DCONST, typ.u_int64)
        v3.aux_int = int64_to_aux_int(-c & 15)
        v2.add_arg2(x, v3)
        v.add_arg2(v0, v2)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_ARM64_RORW)
        v.type = t
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_O_RSHIFT_LL, typ.u_int32)
        v0.aux_int = int64_to_aux_int(16)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT16TO32, typ.u_int32)
        v1.add_arg(x)
        v0.add_arg2(v1, v1)
        let mutable v2 = b.new_value0(v.pos, OP_ARM64_NEG, typ.int64)
        v2.add_arg(y)
        v.add_arg2(v0, v2)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_rotate_left32 cmd/compile/internal/ssa.rewriteValueARM64_OpRotateLeft32
function rewrite_value_arm64_op_rotate_left32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARM64_RORW)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_NEG, y.type)
        v0.add_arg(y)
        v.add_arg2(x, v0)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_rotate_left64 cmd/compile/internal/ssa.rewriteValueARM64_OpRotateLeft64
function rewrite_value_arm64_op_rotate_left64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARM64_ROR)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_NEG, y.type)
        v0.add_arg(y)
        v.add_arg2(x, v0)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_rotate_left8 cmd/compile/internal/ssa.rewriteValueARM64_OpRotateLeft8
function rewrite_value_arm64_op_rotate_left8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let x = v_0
        if v_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        v.reset(OP_OR8)
        let mutable v0 = b.new_value0(v.pos, OP_LSH8X64, t)
        let mutable v1 = b.new_value0(v.pos, OP_ARM64_MOV_DCONST, typ.u_int64)
        v1.aux_int = int64_to_aux_int(c & 7)
        v0.add_arg2(x, v1)
        let mutable v2 = b.new_value0(v.pos, OP_RSH8_UX64, t)
        let mutable v3 = b.new_value0(v.pos, OP_ARM64_MOV_DCONST, typ.u_int64)
        v3.aux_int = int64_to_aux_int(-c & 7)
        v2.add_arg2(x, v3)
        v.add_arg2(v0, v2)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_ARM64_OR)
        v.type = t
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_SLL, t)
        let mutable v1 = b.new_value0(v.pos, OP_ARM64_AN_DCONST, typ.int64)
        v1.aux_int = int64_to_aux_int(7)
        v1.add_arg(y)
        v0.add_arg2(x, v1)
        let mutable v2 = b.new_value0(v.pos, OP_ARM64_SRL, t)
        let mutable v3 = b.new_value0(v.pos, OP_ZERO_EXT8TO64, typ.u_int64)
        v3.add_arg(x)
        let mutable v4 = b.new_value0(v.pos, OP_ARM64_AN_DCONST, typ.int64)
        v4.aux_int = int64_to_aux_int(7)
        let mutable v5 = b.new_value0(v.pos, OP_ARM64_NEG, typ.int64)
        v5.add_arg(y)
        v4.add_arg(v5)
        v2.add_arg2(v3, v4)
        v.add_arg2(v0, v2)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_rsh16_ux16 cmd/compile/internal/ssa.rewriteValueARM64_OpRsh16Ux16
function rewrite_value_arm64_op_rsh16_ux16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let bounded = aux_int_to_bool(v.aux_int)
        let x = v_0
        let y = v_1
        v.reset(OP_RSH64_UX16)
        v.type = t
        v.aux_int = bool_to_aux_int(bounded)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT16TO64, typ.u_int64)
        v0.add_arg(x)
        v.add_arg2(v0, y)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_rsh16_ux32 cmd/compile/internal/ssa.rewriteValueARM64_OpRsh16Ux32
function rewrite_value_arm64_op_rsh16_ux32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let bounded = aux_int_to_bool(v.aux_int)
        let x = v_0
        let y = v_1
        v.reset(OP_RSH64_UX32)
        v.type = t
        v.aux_int = bool_to_aux_int(bounded)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT16TO64, typ.u_int64)
        v0.add_arg(x)
        v.add_arg2(v0, y)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_rsh16_ux64 cmd/compile/internal/ssa.rewriteValueARM64_OpRsh16Ux64
function rewrite_value_arm64_op_rsh16_ux64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let bounded = aux_int_to_bool(v.aux_int)
        let x = v_0
        let y = v_1
        v.reset(OP_RSH64_UX64)
        v.type = t
        v.aux_int = bool_to_aux_int(bounded)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT16TO64, typ.u_int64)
        v0.add_arg(x)
        v.add_arg2(v0, y)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_rsh16_ux8 cmd/compile/internal/ssa.rewriteValueARM64_OpRsh16Ux8
function rewrite_value_arm64_op_rsh16_ux8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let bounded = aux_int_to_bool(v.aux_int)
        let x = v_0
        let y = v_1
        v.reset(OP_RSH64_UX8)
        v.type = t
        v.aux_int = bool_to_aux_int(bounded)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT16TO64, typ.u_int64)
        v0.add_arg(x)
        v.add_arg2(v0, y)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_rsh16x16 cmd/compile/internal/ssa.rewriteValueARM64_OpRsh16x16
function rewrite_value_arm64_op_rsh16x16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let bounded = aux_int_to_bool(v.aux_int)
        let x = v_0
        let y = v_1
        v.reset(OP_RSH64X16)
        v.type = t
        v.aux_int = bool_to_aux_int(bounded)
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT16TO64, typ.int64)
        v0.add_arg(x)
        v.add_arg2(v0, y)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_rsh16x32 cmd/compile/internal/ssa.rewriteValueARM64_OpRsh16x32
function rewrite_value_arm64_op_rsh16x32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let bounded = aux_int_to_bool(v.aux_int)
        let x = v_0
        let y = v_1
        v.reset(OP_RSH64X32)
        v.type = t
        v.aux_int = bool_to_aux_int(bounded)
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT16TO64, typ.int64)
        v0.add_arg(x)
        v.add_arg2(v0, y)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_rsh16x64 cmd/compile/internal/ssa.rewriteValueARM64_OpRsh16x64
function rewrite_value_arm64_op_rsh16x64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let bounded = aux_int_to_bool(v.aux_int)
        let x = v_0
        let y = v_1
        v.reset(OP_RSH64X64)
        v.type = t
        v.aux_int = bool_to_aux_int(bounded)
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT16TO64, typ.int64)
        v0.add_arg(x)
        v.add_arg2(v0, y)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_rsh16x8 cmd/compile/internal/ssa.rewriteValueARM64_OpRsh16x8
function rewrite_value_arm64_op_rsh16x8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let bounded = aux_int_to_bool(v.aux_int)
        let x = v_0
        let y = v_1
        v.reset(OP_RSH64X8)
        v.type = t
        v.aux_int = bool_to_aux_int(bounded)
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT16TO64, typ.int64)
        v0.add_arg(x)
        v.add_arg2(v0, y)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_rsh32_ux16 cmd/compile/internal/ssa.rewriteValueARM64_OpRsh32Ux16
function rewrite_value_arm64_op_rsh32_ux16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let bounded = aux_int_to_bool(v.aux_int)
        let x = v_0
        let y = v_1
        v.reset(OP_RSH64_UX16)
        v.type = t
        v.aux_int = bool_to_aux_int(bounded)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT32TO64, typ.u_int64)
        v0.add_arg(x)
        v.add_arg2(v0, y)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_rsh32_ux32 cmd/compile/internal/ssa.rewriteValueARM64_OpRsh32Ux32
function rewrite_value_arm64_op_rsh32_ux32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let bounded = aux_int_to_bool(v.aux_int)
        let x = v_0
        let y = v_1
        v.reset(OP_RSH64_UX32)
        v.type = t
        v.aux_int = bool_to_aux_int(bounded)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT32TO64, typ.u_int64)
        v0.add_arg(x)
        v.add_arg2(v0, y)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_rsh32_ux64 cmd/compile/internal/ssa.rewriteValueARM64_OpRsh32Ux64
function rewrite_value_arm64_op_rsh32_ux64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let bounded = aux_int_to_bool(v.aux_int)
        let x = v_0
        let y = v_1
        v.reset(OP_RSH64_UX64)
        v.type = t
        v.aux_int = bool_to_aux_int(bounded)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT32TO64, typ.u_int64)
        v0.add_arg(x)
        v.add_arg2(v0, y)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_rsh32_ux8 cmd/compile/internal/ssa.rewriteValueARM64_OpRsh32Ux8
function rewrite_value_arm64_op_rsh32_ux8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let bounded = aux_int_to_bool(v.aux_int)
        let x = v_0
        let y = v_1
        v.reset(OP_RSH64_UX8)
        v.type = t
        v.aux_int = bool_to_aux_int(bounded)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT32TO64, typ.u_int64)
        v0.add_arg(x)
        v.add_arg2(v0, y)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_rsh32x16 cmd/compile/internal/ssa.rewriteValueARM64_OpRsh32x16
function rewrite_value_arm64_op_rsh32x16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let bounded = aux_int_to_bool(v.aux_int)
        let x = v_0
        let y = v_1
        v.reset(OP_RSH64X16)
        v.type = t
        v.aux_int = bool_to_aux_int(bounded)
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT32TO64, typ.int64)
        v0.add_arg(x)
        v.add_arg2(v0, y)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_rsh32x32 cmd/compile/internal/ssa.rewriteValueARM64_OpRsh32x32
function rewrite_value_arm64_op_rsh32x32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let bounded = aux_int_to_bool(v.aux_int)
        let x = v_0
        let y = v_1
        v.reset(OP_RSH64X32)
        v.type = t
        v.aux_int = bool_to_aux_int(bounded)
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT32TO64, typ.int64)
        v0.add_arg(x)
        v.add_arg2(v0, y)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_rsh32x64 cmd/compile/internal/ssa.rewriteValueARM64_OpRsh32x64
function rewrite_value_arm64_op_rsh32x64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let bounded = aux_int_to_bool(v.aux_int)
        let x = v_0
        let y = v_1
        v.reset(OP_RSH64X64)
        v.type = t
        v.aux_int = bool_to_aux_int(bounded)
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT32TO64, typ.int64)
        v0.add_arg(x)
        v.add_arg2(v0, y)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_rsh32x8 cmd/compile/internal/ssa.rewriteValueARM64_OpRsh32x8
function rewrite_value_arm64_op_rsh32x8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let bounded = aux_int_to_bool(v.aux_int)
        let x = v_0
        let y = v_1
        v.reset(OP_RSH64X8)
        v.type = t
        v.aux_int = bool_to_aux_int(bounded)
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT32TO64, typ.int64)
        v0.add_arg(x)
        v.add_arg2(v0, y)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_rsh64_ux16 cmd/compile/internal/ssa.rewriteValueARM64_OpRsh64Ux16
function rewrite_value_arm64_op_rsh64_ux16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP_ARM64_SRL)
        v.type = t
        v.add_arg2(x, y)
        return true
    }
    loop {
        let t = v.type
        let bounded = aux_int_to_bool(v.aux_int)
        let x = v_0
        let y = v_1
        if not (not shift_is_bounded(v)) {
            break
        }
        v.reset(OP_RSH64_UX32)
        v.type = t
        v.aux_int = bool_to_aux_int(bounded)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT16TO32, typ.u_int32)
        v0.add_arg(y)
        v.add_arg2(x, v0)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_rsh64_ux32 cmd/compile/internal/ssa.rewriteValueARM64_OpRsh64Ux32
function rewrite_value_arm64_op_rsh64_ux32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP_ARM64_SRL)
        v.type = t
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
        v.reset(OP_ARM64_CSEL)
        v.aux_int = op_to_aux_int(OP_ARM64_LESS_THAN_U)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_SRL, t)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_CONST64, t)
        v1.aux_int = int64_to_aux_int(0)
        let mutable v2 = b.new_value0(v.pos, OP_ARM64_CMP_WCONST, types::type_flags)
        v2.aux_int = int32_to_aux_int(64)
        v2.add_arg(y)
        v.add_arg3(v0, v1, v2)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_rsh64_ux64 cmd/compile/internal/ssa.rewriteValueARM64_OpRsh64Ux64
function rewrite_value_arm64_op_rsh64_ux64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP_ARM64_SRL)
        v.type = t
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
        v.reset(OP_ARM64_CSEL)
        v.aux_int = op_to_aux_int(OP_ARM64_LESS_THAN_U)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_SRL, t)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_CONST64, t)
        v1.aux_int = int64_to_aux_int(0)
        let mutable v2 = b.new_value0(v.pos, OP_ARM64_CM_PCONST, types::type_flags)
        v2.aux_int = int64_to_aux_int(64)
        v2.add_arg(y)
        v.add_arg3(v0, v1, v2)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_rsh64_ux8 cmd/compile/internal/ssa.rewriteValueARM64_OpRsh64Ux8
function rewrite_value_arm64_op_rsh64_ux8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP_ARM64_SRL)
        v.type = t
        v.add_arg2(x, y)
        return true
    }
    loop {
        let t = v.type
        let bounded = aux_int_to_bool(v.aux_int)
        let x = v_0
        let y = v_1
        if not (not shift_is_bounded(v)) {
            break
        }
        v.reset(OP_RSH64_UX32)
        v.type = t
        v.aux_int = bool_to_aux_int(bounded)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT8TO32, typ.u_int32)
        v0.add_arg(y)
        v.add_arg2(x, v0)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_rsh64x16 cmd/compile/internal/ssa.rewriteValueARM64_OpRsh64x16
function rewrite_value_arm64_op_rsh64x16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP_ARM64_SRA)
        v.type = t
        v.add_arg2(x, y)
        return true
    }
    loop {
        let t = v.type
        let bounded = aux_int_to_bool(v.aux_int)
        let x = v_0
        let y = v_1
        if not (not shift_is_bounded(v)) {
            break
        }
        v.reset(OP_RSH64X32)
        v.type = t
        v.aux_int = bool_to_aux_int(bounded)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT16TO32, typ.u_int32)
        v0.add_arg(y)
        v.add_arg2(x, v0)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_rsh64x32 cmd/compile/internal/ssa.rewriteValueARM64_OpRsh64x32
function rewrite_value_arm64_op_rsh64x32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP_ARM64_SRA)
        v.type = t
        v.add_arg2(x, y)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if not (not shift_is_bounded(v)) {
            break
        }
        v.reset(OP_ARM64_SRA)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_CSEL, y.type)
        v0.aux_int = op_to_aux_int(OP_ARM64_LESS_THAN_U)
        let mutable v1 = b.new_value0(v.pos, OP_CONST64, y.type)
        v1.aux_int = int64_to_aux_int(63)
        let mutable v2 = b.new_value0(v.pos, OP_ARM64_CMP_WCONST, types::type_flags)
        v2.aux_int = int32_to_aux_int(64)
        v2.add_arg(y)
        v0.add_arg3(y, v1, v2)
        v.add_arg2(x, v0)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_rsh64x64 cmd/compile/internal/ssa.rewriteValueARM64_OpRsh64x64
function rewrite_value_arm64_op_rsh64x64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP_ARM64_SRA)
        v.type = t
        v.add_arg2(x, y)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if not (not shift_is_bounded(v)) {
            break
        }
        v.reset(OP_ARM64_SRA)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_CSEL, y.type)
        v0.aux_int = op_to_aux_int(OP_ARM64_LESS_THAN_U)
        let mutable v1 = b.new_value0(v.pos, OP_CONST64, y.type)
        v1.aux_int = int64_to_aux_int(63)
        let mutable v2 = b.new_value0(v.pos, OP_ARM64_CM_PCONST, types::type_flags)
        v2.aux_int = int64_to_aux_int(64)
        v2.add_arg(y)
        v0.add_arg3(y, v1, v2)
        v.add_arg2(x, v0)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_rsh64x8 cmd/compile/internal/ssa.rewriteValueARM64_OpRsh64x8
function rewrite_value_arm64_op_rsh64x8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP_ARM64_SRA)
        v.type = t
        v.add_arg2(x, y)
        return true
    }
    loop {
        let t = v.type
        let bounded = aux_int_to_bool(v.aux_int)
        let x = v_0
        let y = v_1
        if not (not shift_is_bounded(v)) {
            break
        }
        v.reset(OP_RSH64X32)
        v.type = t
        v.aux_int = bool_to_aux_int(bounded)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT8TO32, typ.u_int32)
        v0.add_arg(y)
        v.add_arg2(x, v0)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_rsh8_ux16 cmd/compile/internal/ssa.rewriteValueARM64_OpRsh8Ux16
function rewrite_value_arm64_op_rsh8_ux16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let bounded = aux_int_to_bool(v.aux_int)
        let x = v_0
        let y = v_1
        v.reset(OP_RSH64_UX16)
        v.type = t
        v.aux_int = bool_to_aux_int(bounded)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT8TO64, typ.u_int64)
        v0.add_arg(x)
        v.add_arg2(v0, y)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_rsh8_ux32 cmd/compile/internal/ssa.rewriteValueARM64_OpRsh8Ux32
function rewrite_value_arm64_op_rsh8_ux32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let bounded = aux_int_to_bool(v.aux_int)
        let x = v_0
        let y = v_1
        v.reset(OP_RSH64_UX32)
        v.type = t
        v.aux_int = bool_to_aux_int(bounded)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT8TO64, typ.u_int64)
        v0.add_arg(x)
        v.add_arg2(v0, y)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_rsh8_ux64 cmd/compile/internal/ssa.rewriteValueARM64_OpRsh8Ux64
function rewrite_value_arm64_op_rsh8_ux64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let bounded = aux_int_to_bool(v.aux_int)
        let x = v_0
        let y = v_1
        v.reset(OP_RSH64_UX64)
        v.type = t
        v.aux_int = bool_to_aux_int(bounded)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT8TO64, typ.u_int64)
        v0.add_arg(x)
        v.add_arg2(v0, y)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_rsh8_ux8 cmd/compile/internal/ssa.rewriteValueARM64_OpRsh8Ux8
function rewrite_value_arm64_op_rsh8_ux8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let bounded = aux_int_to_bool(v.aux_int)
        let x = v_0
        let y = v_1
        v.reset(OP_RSH64_UX8)
        v.type = t
        v.aux_int = bool_to_aux_int(bounded)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT8TO64, typ.u_int64)
        v0.add_arg(x)
        v.add_arg2(v0, y)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_rsh8x16 cmd/compile/internal/ssa.rewriteValueARM64_OpRsh8x16
function rewrite_value_arm64_op_rsh8x16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let bounded = aux_int_to_bool(v.aux_int)
        let x = v_0
        let y = v_1
        v.reset(OP_RSH64X16)
        v.type = t
        v.aux_int = bool_to_aux_int(bounded)
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT8TO64, typ.int64)
        v0.add_arg(x)
        v.add_arg2(v0, y)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_rsh8x32 cmd/compile/internal/ssa.rewriteValueARM64_OpRsh8x32
function rewrite_value_arm64_op_rsh8x32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let bounded = aux_int_to_bool(v.aux_int)
        let x = v_0
        let y = v_1
        v.reset(OP_RSH64X32)
        v.type = t
        v.aux_int = bool_to_aux_int(bounded)
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT8TO64, typ.int64)
        v0.add_arg(x)
        v.add_arg2(v0, y)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_rsh8x64 cmd/compile/internal/ssa.rewriteValueARM64_OpRsh8x64
function rewrite_value_arm64_op_rsh8x64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let bounded = aux_int_to_bool(v.aux_int)
        let x = v_0
        let y = v_1
        v.reset(OP_RSH64X64)
        v.type = t
        v.aux_int = bool_to_aux_int(bounded)
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT8TO64, typ.int64)
        v0.add_arg(x)
        v.add_arg2(v0, y)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_rsh8x8 cmd/compile/internal/ssa.rewriteValueARM64_OpRsh8x8
function rewrite_value_arm64_op_rsh8x8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let bounded = aux_int_to_bool(v.aux_int)
        let x = v_0
        let y = v_1
        v.reset(OP_RSH64X8)
        v.type = t
        v.aux_int = bool_to_aux_int(bounded)
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT8TO64, typ.int64)
        v0.add_arg(x)
        v.add_arg2(v0, y)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_select0 cmd/compile/internal/ssa.rewriteValueARM64_OpSelect0
function rewrite_value_arm64_op_select0(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        if v_0.op != OP_MUL64UHILO {
            break
        }
        let y = v_0.args[1]
        let x = v_0.args[0]
        v.reset(OP_ARM64_UMULH)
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
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_ADC_SFLAGS, types::new_tuple(typ.u_int64, types::type_flags))
        let mutable v1 = b.new_value0(v.pos, OP_SELECT1, types::type_flags)
        let mutable v2 = b.new_value0(v.pos, OP_ARM64_ADD_SCONSTFLAGS, types::new_tuple(typ.u_int64, types::type_flags))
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
        let bo = v_0.args[2]
        let x = v_0.args[0]
        let y = v_0.args[1]
        v.reset(OP_SELECT0)
        v.type = typ.u_int64
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_SBC_SFLAGS, types::new_tuple(typ.u_int64, types::type_flags))
        let mutable v1 = b.new_value0(v.pos, OP_SELECT1, types::type_flags)
        let mutable v2 = b.new_value0(v.pos, OP_ARM64_NEG_SFLAGS, types::new_tuple(typ.u_int64, types::type_flags))
        v2.add_arg(bo)
        v1.add_arg(v2)
        v0.add_arg3(x, y, v1)
        v.add_arg(v0)
        return true
    }
    loop {
        if v_0.op != OP_MUL64UOVER {
            break
        }
        let y = v_0.args[1]
        let x = v_0.args[0]
        v.reset(OP_ARM64_MUL)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_select1 cmd/compile/internal/ssa.rewriteValueARM64_OpSelect1
function rewrite_value_arm64_op_select1(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        if v_0.op != OP_MUL64UHILO {
            break
        }
        let y = v_0.args[1]
        let x = v_0.args[0]
        v.reset(OP_ARM64_MUL)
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
        v.reset(OP_ARM64_AD_CZEROCARRY)
        v.type = typ.u_int64
        let mutable v0 = b.new_value0(v.pos, OP_SELECT1, types::type_flags)
        let mutable v1 = b.new_value0(v.pos, OP_ARM64_ADC_SFLAGS, types::new_tuple(typ.u_int64, types::type_flags))
        let mutable v2 = b.new_value0(v.pos, OP_SELECT1, types::type_flags)
        let mutable v3 = b.new_value0(v.pos, OP_ARM64_ADD_SCONSTFLAGS, types::new_tuple(typ.u_int64, types::type_flags))
        v3.aux_int = int64_to_aux_int(-1)
        v3.add_arg(c)
        v2.add_arg(v3)
        v1.add_arg3(x, y, v2)
        v0.add_arg(v1)
        v.add_arg(v0)
        return true
    }
    loop {
        if v_0.op != OP_SUB64BORROW {
            break
        }
        let bo = v_0.args[2]
        let x = v_0.args[0]
        let y = v_0.args[1]
        v.reset(OP_ARM64_NEG)
        v.type = typ.u_int64
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_NG_CZEROCARRY, typ.u_int64)
        let mutable v1 = b.new_value0(v.pos, OP_SELECT1, types::type_flags)
        let mutable v2 = b.new_value0(v.pos, OP_ARM64_SBC_SFLAGS, types::new_tuple(typ.u_int64, types::type_flags))
        let mutable v3 = b.new_value0(v.pos, OP_SELECT1, types::type_flags)
        let mutable v4 = b.new_value0(v.pos, OP_ARM64_NEG_SFLAGS, types::new_tuple(typ.u_int64, types::type_flags))
        v4.add_arg(bo)
        v3.add_arg(v4)
        v2.add_arg3(x, y, v3)
        v1.add_arg(v2)
        v0.add_arg(v1)
        v.add_arg(v0)
        return true
    }
    loop {
        if v_0.op != OP_MUL64UOVER {
            break
        }
        let y = v_0.args[1]
        let x = v_0.args[0]
        v.reset(OP_ARM64_NOT_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_CM_PCONST, types::type_flags)
        v0.aux_int = int64_to_aux_int(0)
        let mutable v1 = b.new_value0(v.pos, OP_ARM64_UMULH, typ.u_int64)
        v1.add_arg2(x, y)
        v0.add_arg(v1)
        v.add_arg(v0)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_select_n cmd/compile/internal/ssa.rewriteValueARM64_OpSelectN
function rewrite_value_arm64_op_select_n(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let b = v.block
    let config = b.func.config
    loop {
        if aux_int_to_int64(v.aux_int) != 0 {
            break
        }
        let call = v_0
        if call.op != OP_ARM64_CAL_LSTATIC or call.args.length() != 1 {
            break
        }
        let sym = aux_to_call(call.aux)
        let s1 = call.args[0]
        if s1.op != OP_ARM64_MOV_DSTORE {
            break
        }
        _ = s1.args[2]
        let s1_1 = s1.args[1]
        if s1_1.op != OP_ARM64_MOV_DCONST {
            break
        }
        let sz = aux_int_to_int64(s1_1.aux_int)
        let s2 = s1.args[2]
        if s2.op != OP_ARM64_MOV_DSTORE {
            break
        }
        _ = s2.args[2]
        let src = s2.args[1]
        let s3 = s2.args[2]
        if s3.op != OP_ARM64_MOV_DSTORE {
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
        if call.op != OP_ARM64_CAL_LSTATIC or call.args.length() != 4 {
            break
        }
        let sym = aux_to_call(call.aux)
        let mem = call.args[3]
        let dst = call.args[0]
        let src = call.args[1]
        let call_2 = call.args[2]
        if call_2.op != OP_ARM64_MOV_DCONST {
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

//go:linkname rewrite_value_arm64_op_shift_all_left_int16x8 cmd/compile/internal/ssa.rewriteValueARM64_OpShiftAllLeftInt16x8
function rewrite_value_arm64_op_shift_all_left_int16x8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARM64_VSSHL8_H)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_VDUP_HBCAST, typ.vec128)
        v0.aux_int = uint8_to_aux_int(0)
        let mutable v1 = b.new_value0(v.pos, OP_ARM64_VMOV_HINS, typ.vec128)
        v1.aux_int = uint8_to_aux_int(0)
        let mutable v2 = b.new_value0(v.pos, OP_ARM64_CSEL, typ.u_int64)
        v2.aux_int = op_to_aux_int(OP_ARM64_LESS_THAN_U)
        let mutable v3 = b.new_value0(v.pos, OP_ARM64_MOV_DCONST, typ.u_int64)
        v3.aux_int = int64_to_aux_int(127)
        let mutable v4 = b.new_value0(v.pos, OP_ARM64_CM_PCONST, types::type_flags)
        v4.aux_int = int64_to_aux_int(127)
        v4.add_arg(y)
        v2.add_arg3(y, v3, v4)
        v1.add_arg2(x, v2)
        v0.add_arg(v1)
        v.add_arg2(x, v0)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_shift_all_left_int32x4 cmd/compile/internal/ssa.rewriteValueARM64_OpShiftAllLeftInt32x4
function rewrite_value_arm64_op_shift_all_left_int32x4(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARM64_VSSHL4_S)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_VDUP_SBCAST, typ.vec128)
        v0.aux_int = uint8_to_aux_int(0)
        let mutable v1 = b.new_value0(v.pos, OP_ARM64_VMOV_SINS, typ.vec128)
        v1.aux_int = uint8_to_aux_int(0)
        let mutable v2 = b.new_value0(v.pos, OP_ARM64_CSEL, typ.u_int64)
        v2.aux_int = op_to_aux_int(OP_ARM64_LESS_THAN_U)
        let mutable v3 = b.new_value0(v.pos, OP_ARM64_MOV_DCONST, typ.u_int64)
        v3.aux_int = int64_to_aux_int(127)
        let mutable v4 = b.new_value0(v.pos, OP_ARM64_CM_PCONST, types::type_flags)
        v4.aux_int = int64_to_aux_int(127)
        v4.add_arg(y)
        v2.add_arg3(y, v3, v4)
        v1.add_arg2(x, v2)
        v0.add_arg(v1)
        v.add_arg2(x, v0)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_shift_all_left_int64x2 cmd/compile/internal/ssa.rewriteValueARM64_OpShiftAllLeftInt64x2
function rewrite_value_arm64_op_shift_all_left_int64x2(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARM64_VSSHL2_D)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_VDUP_DBCAST, typ.vec128)
        v0.aux_int = uint8_to_aux_int(0)
        let mutable v1 = b.new_value0(v.pos, OP_ARM64_VMOV_DINS, typ.vec128)
        v1.aux_int = uint8_to_aux_int(0)
        let mutable v2 = b.new_value0(v.pos, OP_ARM64_CSEL, typ.u_int64)
        v2.aux_int = op_to_aux_int(OP_ARM64_LESS_THAN_U)
        let mutable v3 = b.new_value0(v.pos, OP_ARM64_MOV_DCONST, typ.u_int64)
        v3.aux_int = int64_to_aux_int(127)
        let mutable v4 = b.new_value0(v.pos, OP_ARM64_CM_PCONST, types::type_flags)
        v4.aux_int = int64_to_aux_int(127)
        v4.add_arg(y)
        v2.add_arg3(y, v3, v4)
        v1.add_arg2(x, v2)
        v0.add_arg(v1)
        v.add_arg2(x, v0)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_shift_all_left_int8x16 cmd/compile/internal/ssa.rewriteValueARM64_OpShiftAllLeftInt8x16
function rewrite_value_arm64_op_shift_all_left_int8x16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARM64_VSSHL16_B)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_VDUP_BBCAST, typ.vec128)
        v0.aux_int = uint8_to_aux_int(0)
        let mutable v1 = b.new_value0(v.pos, OP_ARM64_VMOV_BINS, typ.vec128)
        v1.aux_int = uint8_to_aux_int(0)
        let mutable v2 = b.new_value0(v.pos, OP_ARM64_CSEL, typ.u_int64)
        v2.aux_int = op_to_aux_int(OP_ARM64_LESS_THAN_U)
        let mutable v3 = b.new_value0(v.pos, OP_ARM64_MOV_DCONST, typ.u_int64)
        v3.aux_int = int64_to_aux_int(127)
        let mutable v4 = b.new_value0(v.pos, OP_ARM64_CM_PCONST, types::type_flags)
        v4.aux_int = int64_to_aux_int(127)
        v4.add_arg(y)
        v2.add_arg3(y, v3, v4)
        v1.add_arg2(x, v2)
        v0.add_arg(v1)
        v.add_arg2(x, v0)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_shift_all_left_uint16x8 cmd/compile/internal/ssa.rewriteValueARM64_OpShiftAllLeftUint16x8
function rewrite_value_arm64_op_shift_all_left_uint16x8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARM64_VUSHL8_H)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_VDUP_HBCAST, typ.vec128)
        v0.aux_int = uint8_to_aux_int(0)
        let mutable v1 = b.new_value0(v.pos, OP_ARM64_VMOV_HINS, typ.vec128)
        v1.aux_int = uint8_to_aux_int(0)
        let mutable v2 = b.new_value0(v.pos, OP_ARM64_CSEL, typ.u_int64)
        v2.aux_int = op_to_aux_int(OP_ARM64_LESS_THAN_U)
        let mutable v3 = b.new_value0(v.pos, OP_ARM64_MOV_DCONST, typ.u_int64)
        v3.aux_int = int64_to_aux_int(127)
        let mutable v4 = b.new_value0(v.pos, OP_ARM64_CM_PCONST, types::type_flags)
        v4.aux_int = int64_to_aux_int(127)
        v4.add_arg(y)
        v2.add_arg3(y, v3, v4)
        v1.add_arg2(x, v2)
        v0.add_arg(v1)
        v.add_arg2(x, v0)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_shift_all_left_uint32x4 cmd/compile/internal/ssa.rewriteValueARM64_OpShiftAllLeftUint32x4
function rewrite_value_arm64_op_shift_all_left_uint32x4(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARM64_VUSHL4_S)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_VDUP_SBCAST, typ.vec128)
        v0.aux_int = uint8_to_aux_int(0)
        let mutable v1 = b.new_value0(v.pos, OP_ARM64_VMOV_SINS, typ.vec128)
        v1.aux_int = uint8_to_aux_int(0)
        let mutable v2 = b.new_value0(v.pos, OP_ARM64_CSEL, typ.u_int64)
        v2.aux_int = op_to_aux_int(OP_ARM64_LESS_THAN_U)
        let mutable v3 = b.new_value0(v.pos, OP_ARM64_MOV_DCONST, typ.u_int64)
        v3.aux_int = int64_to_aux_int(127)
        let mutable v4 = b.new_value0(v.pos, OP_ARM64_CM_PCONST, types::type_flags)
        v4.aux_int = int64_to_aux_int(127)
        v4.add_arg(y)
        v2.add_arg3(y, v3, v4)
        v1.add_arg2(x, v2)
        v0.add_arg(v1)
        v.add_arg2(x, v0)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_shift_all_left_uint64x2 cmd/compile/internal/ssa.rewriteValueARM64_OpShiftAllLeftUint64x2
function rewrite_value_arm64_op_shift_all_left_uint64x2(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARM64_VUSHL2_D)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_VDUP_DBCAST, typ.vec128)
        v0.aux_int = uint8_to_aux_int(0)
        let mutable v1 = b.new_value0(v.pos, OP_ARM64_VMOV_DINS, typ.vec128)
        v1.aux_int = uint8_to_aux_int(0)
        let mutable v2 = b.new_value0(v.pos, OP_ARM64_CSEL, typ.u_int64)
        v2.aux_int = op_to_aux_int(OP_ARM64_LESS_THAN_U)
        let mutable v3 = b.new_value0(v.pos, OP_ARM64_MOV_DCONST, typ.u_int64)
        v3.aux_int = int64_to_aux_int(127)
        let mutable v4 = b.new_value0(v.pos, OP_ARM64_CM_PCONST, types::type_flags)
        v4.aux_int = int64_to_aux_int(127)
        v4.add_arg(y)
        v2.add_arg3(y, v3, v4)
        v1.add_arg2(x, v2)
        v0.add_arg(v1)
        v.add_arg2(x, v0)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_shift_all_left_uint8x16 cmd/compile/internal/ssa.rewriteValueARM64_OpShiftAllLeftUint8x16
function rewrite_value_arm64_op_shift_all_left_uint8x16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARM64_VUSHL16_B)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_VDUP_BBCAST, typ.vec128)
        v0.aux_int = uint8_to_aux_int(0)
        let mutable v1 = b.new_value0(v.pos, OP_ARM64_VMOV_BINS, typ.vec128)
        v1.aux_int = uint8_to_aux_int(0)
        let mutable v2 = b.new_value0(v.pos, OP_ARM64_CSEL, typ.u_int64)
        v2.aux_int = op_to_aux_int(OP_ARM64_LESS_THAN_U)
        let mutable v3 = b.new_value0(v.pos, OP_ARM64_MOV_DCONST, typ.u_int64)
        v3.aux_int = int64_to_aux_int(127)
        let mutable v4 = b.new_value0(v.pos, OP_ARM64_CM_PCONST, types::type_flags)
        v4.aux_int = int64_to_aux_int(127)
        v4.add_arg(y)
        v2.add_arg3(y, v3, v4)
        v1.add_arg2(x, v2)
        v0.add_arg(v1)
        v.add_arg2(x, v0)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_shift_all_right_int16x8 cmd/compile/internal/ssa.rewriteValueARM64_OpShiftAllRightInt16x8
function rewrite_value_arm64_op_shift_all_right_int16x8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARM64_VSSHL8_H)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_VDUP_HBCAST, typ.vec128)
        v0.aux_int = uint8_to_aux_int(0)
        let mutable v1 = b.new_value0(v.pos, OP_ARM64_VMOV_HINS, typ.vec128)
        v1.aux_int = uint8_to_aux_int(0)
        let mutable v2 = b.new_value0(v.pos, OP_ARM64_NEG, typ.int64)
        let mutable v3 = b.new_value0(v.pos, OP_ARM64_CSEL, typ.u_int64)
        v3.aux_int = op_to_aux_int(OP_ARM64_LESS_THAN_U)
        let mutable v4 = b.new_value0(v.pos, OP_ARM64_MOV_DCONST, typ.u_int64)
        v4.aux_int = int64_to_aux_int(127)
        let mutable v5 = b.new_value0(v.pos, OP_ARM64_CM_PCONST, types::type_flags)
        v5.aux_int = int64_to_aux_int(127)
        v5.add_arg(y)
        v3.add_arg3(y, v4, v5)
        v2.add_arg(v3)
        v1.add_arg2(x, v2)
        v0.add_arg(v1)
        v.add_arg2(x, v0)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_shift_all_right_int32x4 cmd/compile/internal/ssa.rewriteValueARM64_OpShiftAllRightInt32x4
function rewrite_value_arm64_op_shift_all_right_int32x4(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARM64_VSSHL4_S)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_VDUP_SBCAST, typ.vec128)
        v0.aux_int = uint8_to_aux_int(0)
        let mutable v1 = b.new_value0(v.pos, OP_ARM64_VMOV_SINS, typ.vec128)
        v1.aux_int = uint8_to_aux_int(0)
        let mutable v2 = b.new_value0(v.pos, OP_ARM64_NEG, typ.int64)
        let mutable v3 = b.new_value0(v.pos, OP_ARM64_CSEL, typ.u_int64)
        v3.aux_int = op_to_aux_int(OP_ARM64_LESS_THAN_U)
        let mutable v4 = b.new_value0(v.pos, OP_ARM64_MOV_DCONST, typ.u_int64)
        v4.aux_int = int64_to_aux_int(127)
        let mutable v5 = b.new_value0(v.pos, OP_ARM64_CM_PCONST, types::type_flags)
        v5.aux_int = int64_to_aux_int(127)
        v5.add_arg(y)
        v3.add_arg3(y, v4, v5)
        v2.add_arg(v3)
        v1.add_arg2(x, v2)
        v0.add_arg(v1)
        v.add_arg2(x, v0)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_shift_all_right_int64x2 cmd/compile/internal/ssa.rewriteValueARM64_OpShiftAllRightInt64x2
function rewrite_value_arm64_op_shift_all_right_int64x2(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARM64_VSSHL2_D)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_VDUP_DBCAST, typ.vec128)
        v0.aux_int = uint8_to_aux_int(0)
        let mutable v1 = b.new_value0(v.pos, OP_ARM64_VMOV_DINS, typ.vec128)
        v1.aux_int = uint8_to_aux_int(0)
        let mutable v2 = b.new_value0(v.pos, OP_ARM64_NEG, typ.int64)
        let mutable v3 = b.new_value0(v.pos, OP_ARM64_CSEL, typ.u_int64)
        v3.aux_int = op_to_aux_int(OP_ARM64_LESS_THAN_U)
        let mutable v4 = b.new_value0(v.pos, OP_ARM64_MOV_DCONST, typ.u_int64)
        v4.aux_int = int64_to_aux_int(127)
        let mutable v5 = b.new_value0(v.pos, OP_ARM64_CM_PCONST, types::type_flags)
        v5.aux_int = int64_to_aux_int(127)
        v5.add_arg(y)
        v3.add_arg3(y, v4, v5)
        v2.add_arg(v3)
        v1.add_arg2(x, v2)
        v0.add_arg(v1)
        v.add_arg2(x, v0)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_shift_all_right_int8x16 cmd/compile/internal/ssa.rewriteValueARM64_OpShiftAllRightInt8x16
function rewrite_value_arm64_op_shift_all_right_int8x16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARM64_VSSHL16_B)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_VDUP_BBCAST, typ.vec128)
        v0.aux_int = uint8_to_aux_int(0)
        let mutable v1 = b.new_value0(v.pos, OP_ARM64_VMOV_BINS, typ.vec128)
        v1.aux_int = uint8_to_aux_int(0)
        let mutable v2 = b.new_value0(v.pos, OP_ARM64_NEG, typ.int64)
        let mutable v3 = b.new_value0(v.pos, OP_ARM64_CSEL, typ.u_int64)
        v3.aux_int = op_to_aux_int(OP_ARM64_LESS_THAN_U)
        let mutable v4 = b.new_value0(v.pos, OP_ARM64_MOV_DCONST, typ.u_int64)
        v4.aux_int = int64_to_aux_int(127)
        let mutable v5 = b.new_value0(v.pos, OP_ARM64_CM_PCONST, types::type_flags)
        v5.aux_int = int64_to_aux_int(127)
        v5.add_arg(y)
        v3.add_arg3(y, v4, v5)
        v2.add_arg(v3)
        v1.add_arg2(x, v2)
        v0.add_arg(v1)
        v.add_arg2(x, v0)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_shift_all_right_uint16x8 cmd/compile/internal/ssa.rewriteValueARM64_OpShiftAllRightUint16x8
function rewrite_value_arm64_op_shift_all_right_uint16x8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARM64_VUSHL8_H)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_VDUP_HBCAST, typ.vec128)
        v0.aux_int = uint8_to_aux_int(0)
        let mutable v1 = b.new_value0(v.pos, OP_ARM64_VMOV_HINS, typ.vec128)
        v1.aux_int = uint8_to_aux_int(0)
        let mutable v2 = b.new_value0(v.pos, OP_ARM64_NEG, typ.int64)
        let mutable v3 = b.new_value0(v.pos, OP_ARM64_CSEL, typ.u_int64)
        v3.aux_int = op_to_aux_int(OP_ARM64_LESS_THAN_U)
        let mutable v4 = b.new_value0(v.pos, OP_ARM64_MOV_DCONST, typ.u_int64)
        v4.aux_int = int64_to_aux_int(127)
        let mutable v5 = b.new_value0(v.pos, OP_ARM64_CM_PCONST, types::type_flags)
        v5.aux_int = int64_to_aux_int(127)
        v5.add_arg(y)
        v3.add_arg3(y, v4, v5)
        v2.add_arg(v3)
        v1.add_arg2(x, v2)
        v0.add_arg(v1)
        v.add_arg2(x, v0)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_shift_all_right_uint32x4 cmd/compile/internal/ssa.rewriteValueARM64_OpShiftAllRightUint32x4
function rewrite_value_arm64_op_shift_all_right_uint32x4(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARM64_VUSHL4_S)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_VDUP_SBCAST, typ.vec128)
        v0.aux_int = uint8_to_aux_int(0)
        let mutable v1 = b.new_value0(v.pos, OP_ARM64_VMOV_SINS, typ.vec128)
        v1.aux_int = uint8_to_aux_int(0)
        let mutable v2 = b.new_value0(v.pos, OP_ARM64_NEG, typ.int64)
        let mutable v3 = b.new_value0(v.pos, OP_ARM64_CSEL, typ.u_int64)
        v3.aux_int = op_to_aux_int(OP_ARM64_LESS_THAN_U)
        let mutable v4 = b.new_value0(v.pos, OP_ARM64_MOV_DCONST, typ.u_int64)
        v4.aux_int = int64_to_aux_int(127)
        let mutable v5 = b.new_value0(v.pos, OP_ARM64_CM_PCONST, types::type_flags)
        v5.aux_int = int64_to_aux_int(127)
        v5.add_arg(y)
        v3.add_arg3(y, v4, v5)
        v2.add_arg(v3)
        v1.add_arg2(x, v2)
        v0.add_arg(v1)
        v.add_arg2(x, v0)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_shift_all_right_uint64x2 cmd/compile/internal/ssa.rewriteValueARM64_OpShiftAllRightUint64x2
function rewrite_value_arm64_op_shift_all_right_uint64x2(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARM64_VUSHL2_D)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_VDUP_DBCAST, typ.vec128)
        v0.aux_int = uint8_to_aux_int(0)
        let mutable v1 = b.new_value0(v.pos, OP_ARM64_VMOV_DINS, typ.vec128)
        v1.aux_int = uint8_to_aux_int(0)
        let mutable v2 = b.new_value0(v.pos, OP_ARM64_NEG, typ.int64)
        let mutable v3 = b.new_value0(v.pos, OP_ARM64_CSEL, typ.u_int64)
        v3.aux_int = op_to_aux_int(OP_ARM64_LESS_THAN_U)
        let mutable v4 = b.new_value0(v.pos, OP_ARM64_MOV_DCONST, typ.u_int64)
        v4.aux_int = int64_to_aux_int(127)
        let mutable v5 = b.new_value0(v.pos, OP_ARM64_CM_PCONST, types::type_flags)
        v5.aux_int = int64_to_aux_int(127)
        v5.add_arg(y)
        v3.add_arg3(y, v4, v5)
        v2.add_arg(v3)
        v1.add_arg2(x, v2)
        v0.add_arg(v1)
        v.add_arg2(x, v0)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_shift_all_right_uint8x16 cmd/compile/internal/ssa.rewriteValueARM64_OpShiftAllRightUint8x16
function rewrite_value_arm64_op_shift_all_right_uint8x16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARM64_VUSHL16_B)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_VDUP_BBCAST, typ.vec128)
        v0.aux_int = uint8_to_aux_int(0)
        let mutable v1 = b.new_value0(v.pos, OP_ARM64_VMOV_BINS, typ.vec128)
        v1.aux_int = uint8_to_aux_int(0)
        let mutable v2 = b.new_value0(v.pos, OP_ARM64_NEG, typ.int64)
        let mutable v3 = b.new_value0(v.pos, OP_ARM64_CSEL, typ.u_int64)
        v3.aux_int = op_to_aux_int(OP_ARM64_LESS_THAN_U)
        let mutable v4 = b.new_value0(v.pos, OP_ARM64_MOV_DCONST, typ.u_int64)
        v4.aux_int = int64_to_aux_int(127)
        let mutable v5 = b.new_value0(v.pos, OP_ARM64_CM_PCONST, types::type_flags)
        v5.aux_int = int64_to_aux_int(127)
        v5.add_arg(y)
        v3.add_arg3(y, v4, v5)
        v2.add_arg(v3)
        v1.add_arg2(x, v2)
        v0.add_arg(v1)
        v.add_arg2(x, v0)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_slicemask cmd/compile/internal/ssa.rewriteValueARM64_OpSlicemask
function rewrite_value_arm64_op_slicemask(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let t = v.type
        let x = v_0
        v.reset(OP_ARM64_SR_ACONST)
        v.aux_int = int64_to_aux_int(63)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_NEG, t)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_arm64_op_store cmd/compile/internal/ssa.rewriteValueARM64_OpStore
function rewrite_value_arm64_op_store(mutable v: &Value) -> boolean {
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
        v.reset(OP_ARM64_MOV_BSTORE)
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
        v.reset(OP_ARM64_MOV_HSTORE)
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
        v.reset(OP_ARM64_MOV_WSTORE)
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
        v.reset(OP_ARM64_MOV_DSTORE)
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
        v.reset(OP_ARM64_FMOV_SSTORE)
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
        v.reset(OP_ARM64_FMOV_DSTORE)
        v.add_arg3(ptr, val, mem)
        return true
    }
    loop {
        let mutable t = aux_to_type(v.aux)
        let ptr = v_0
        let val = v_1
        let mem = v_2
        if not (t.size() == 16) {
            break
        }
        v.reset(OP_ARM64_FMOV_QSTORE)
        v.add_arg3(ptr, val, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_zero cmd/compile/internal/ssa.rewriteValueARM64_OpZero
function rewrite_value_arm64_op_zero(mutable v: &Value) -> boolean {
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
        v.reset(OP_ARM64_MOV_BSTORE)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_MOV_DCONST, typ.u_int64)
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
        v.reset(OP_ARM64_MOV_HSTORE)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_MOV_DCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(0)
        v.add_arg3(ptr, v0, mem)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 4 {
            break
        }
        let ptr = v_0
        let mem = v_1
        v.reset(OP_ARM64_MOV_WSTORE)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_MOV_DCONST, typ.u_int64)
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
        v.reset(OP_ARM64_MOV_BSTORE)
        v.aux_int = int32_to_aux_int(2)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_MOV_DCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(0)
        let mutable v1 = b.new_value0(v.pos, OP_ARM64_MOV_HSTORE, types::type_mem)
        v1.add_arg3(ptr, v0, mem)
        v.add_arg3(ptr, v0, v1)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 5 {
            break
        }
        let ptr = v_0
        let mem = v_1
        v.reset(OP_ARM64_MOV_BSTORE)
        v.aux_int = int32_to_aux_int(4)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_MOV_DCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(0)
        let mutable v1 = b.new_value0(v.pos, OP_ARM64_MOV_WSTORE, types::type_mem)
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
        v.reset(OP_ARM64_MOV_HSTORE)
        v.aux_int = int32_to_aux_int(4)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_MOV_DCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(0)
        let mutable v1 = b.new_value0(v.pos, OP_ARM64_MOV_WSTORE, types::type_mem)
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
        v.reset(OP_ARM64_MOV_WSTORE)
        v.aux_int = int32_to_aux_int(3)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_MOV_DCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(0)
        let mutable v1 = b.new_value0(v.pos, OP_ARM64_MOV_WSTORE, types::type_mem)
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
        v.reset(OP_ARM64_MOV_DSTORE)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_MOV_DCONST, typ.u_int64)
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
        v.reset(OP_ARM64_MOV_BSTORE)
        v.aux_int = int32_to_aux_int(8)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_MOV_DCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(0)
        let mutable v1 = b.new_value0(v.pos, OP_ARM64_MOV_DSTORE, types::type_mem)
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
        v.reset(OP_ARM64_MOV_HSTORE)
        v.aux_int = int32_to_aux_int(8)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_MOV_DCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(0)
        let mutable v1 = b.new_value0(v.pos, OP_ARM64_MOV_DSTORE, types::type_mem)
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
        v.reset(OP_ARM64_MOV_DSTORE)
        v.aux_int = int32_to_aux_int(3)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_MOV_DCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(0)
        let mutable v1 = b.new_value0(v.pos, OP_ARM64_MOV_DSTORE, types::type_mem)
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
        v.reset(OP_ARM64_MOV_WSTORE)
        v.aux_int = int32_to_aux_int(8)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_MOV_DCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(0)
        let mutable v1 = b.new_value0(v.pos, OP_ARM64_MOV_DSTORE, types::type_mem)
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
        v.reset(OP_ARM64_MOV_DSTORE)
        v.aux_int = int32_to_aux_int(5)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_MOV_DCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(0)
        let mutable v1 = b.new_value0(v.pos, OP_ARM64_MOV_DSTORE, types::type_mem)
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
        v.reset(OP_ARM64_MOV_DSTORE)
        v.aux_int = int32_to_aux_int(6)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_MOV_DCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(0)
        let mutable v1 = b.new_value0(v.pos, OP_ARM64_MOV_DSTORE, types::type_mem)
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
        v.reset(OP_ARM64_MOV_DSTORE)
        v.aux_int = int32_to_aux_int(7)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_MOV_DCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(0)
        let mutable v1 = b.new_value0(v.pos, OP_ARM64_MOV_DSTORE, types::type_mem)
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
        v.reset(OP_ARM64_STP)
        v.aux_int = int32_to_aux_int(0)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_MOV_DCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(0)
        v.add_arg4(ptr, v0, v0, mem)
        return true
    }
    loop {
        let s = aux_int_to_int64(v.aux_int)
        let ptr = v_0
        let mem = v_1
        if not (s > 16 and s < 192) {
            break
        }
        v.reset(OP_ARM64_LOWERED_ZERO)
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
        v.reset(OP_ARM64_LOWERED_ZERO_LOOP)
        v.aux_int = int64_to_aux_int(s)
        v.add_arg2(ptr, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_op_zero_simd cmd/compile/internal/ssa.rewriteValueARM64_OpZeroSIMD
function rewrite_value_arm64_op_zero_simd(mutable v: &Value) -> boolean {
    loop {
        let mutable t = v.type
        if not (t.size() == 16) {
            break
        }
        v.reset(OP_ARM64_VMOVI16_B)
        v.type = t
        v.aux_int = uint8_to_aux_int(0)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64_opbroadcast1_to16_int8x16 cmd/compile/internal/ssa.rewriteValueARM64_Opbroadcast1To16Int8x16
function rewrite_value_arm64_opbroadcast1_to16_int8x16(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let x = v_0
        v.reset(OP_ARM64_VDUP_BBCAST)
        v.aux_int = uint8_to_aux_int(0)
        v.add_arg(x)
        return true
    }
}

//go:linkname rewrite_value_arm64_opbroadcast1_to16_uint8x16 cmd/compile/internal/ssa.rewriteValueARM64_Opbroadcast1To16Uint8x16
function rewrite_value_arm64_opbroadcast1_to16_uint8x16(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let x = v_0
        v.reset(OP_ARM64_VDUP_BBCAST)
        v.aux_int = uint8_to_aux_int(0)
        v.add_arg(x)
        return true
    }
}

//go:linkname rewrite_value_arm64_opbroadcast1_to2_float64x2 cmd/compile/internal/ssa.rewriteValueARM64_Opbroadcast1To2Float64x2
function rewrite_value_arm64_opbroadcast1_to2_float64x2(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let x = v_0
        v.reset(OP_ARM64_VDUP_DBCAST)
        v.aux_int = uint8_to_aux_int(0)
        v.add_arg(x)
        return true
    }
}

//go:linkname rewrite_value_arm64_opbroadcast1_to2_int64x2 cmd/compile/internal/ssa.rewriteValueARM64_Opbroadcast1To2Int64x2
function rewrite_value_arm64_opbroadcast1_to2_int64x2(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let x = v_0
        v.reset(OP_ARM64_VDUP_DBCAST)
        v.aux_int = uint8_to_aux_int(0)
        v.add_arg(x)
        return true
    }
}

//go:linkname rewrite_value_arm64_opbroadcast1_to2_uint64x2 cmd/compile/internal/ssa.rewriteValueARM64_Opbroadcast1To2Uint64x2
function rewrite_value_arm64_opbroadcast1_to2_uint64x2(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let x = v_0
        v.reset(OP_ARM64_VDUP_DBCAST)
        v.aux_int = uint8_to_aux_int(0)
        v.add_arg(x)
        return true
    }
}

//go:linkname rewrite_value_arm64_opbroadcast1_to4_float32x4 cmd/compile/internal/ssa.rewriteValueARM64_Opbroadcast1To4Float32x4
function rewrite_value_arm64_opbroadcast1_to4_float32x4(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let x = v_0
        v.reset(OP_ARM64_VDUP_SBCAST)
        v.aux_int = uint8_to_aux_int(0)
        v.add_arg(x)
        return true
    }
}

//go:linkname rewrite_value_arm64_opbroadcast1_to4_int32x4 cmd/compile/internal/ssa.rewriteValueARM64_Opbroadcast1To4Int32x4
function rewrite_value_arm64_opbroadcast1_to4_int32x4(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let x = v_0
        v.reset(OP_ARM64_VDUP_SBCAST)
        v.aux_int = uint8_to_aux_int(0)
        v.add_arg(x)
        return true
    }
}

//go:linkname rewrite_value_arm64_opbroadcast1_to4_uint32x4 cmd/compile/internal/ssa.rewriteValueARM64_Opbroadcast1To4Uint32x4
function rewrite_value_arm64_opbroadcast1_to4_uint32x4(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let x = v_0
        v.reset(OP_ARM64_VDUP_SBCAST)
        v.aux_int = uint8_to_aux_int(0)
        v.add_arg(x)
        return true
    }
}

//go:linkname rewrite_value_arm64_opbroadcast1_to8_int16x8 cmd/compile/internal/ssa.rewriteValueARM64_Opbroadcast1To8Int16x8
function rewrite_value_arm64_opbroadcast1_to8_int16x8(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let x = v_0
        v.reset(OP_ARM64_VDUP_HBCAST)
        v.aux_int = uint8_to_aux_int(0)
        v.add_arg(x)
        return true
    }
}

//go:linkname rewrite_value_arm64_opbroadcast1_to8_uint16x8 cmd/compile/internal/ssa.rewriteValueARM64_Opbroadcast1To8Uint16x8
function rewrite_value_arm64_opbroadcast1_to8_uint16x8(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let x = v_0
        v.reset(OP_ARM64_VDUP_HBCAST)
        v.aux_int = uint8_to_aux_int(0)
        v.add_arg(x)
        return true
    }
}

//go:linkname rewrite_block_arm64 cmd/compile/internal/ssa.rewriteBlockARM64
function rewrite_block_arm64(mutable b: &Block) -> boolean {
    let typ = &b.func.config.types
    when b.kind is {
        BLOCK_ARM64_EQ => {
            while b.controls[0].op == OP_ARM64_CM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int64(v_0.aux_int) != 0 {
                    break
                }
                let z = v_0.args[0]
                if z.op != OP_ARM64_AND {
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
                        let mutable v0 = b.new_value0(v_0.pos, OP_ARM64_TST, types::type_flags)
                        v0.add_arg2(x, y)
                        b.reset_with_control(BLOCK_ARM64_EQ, v0)
                        return true
                        (i0, z_0, z_1) = (i0 + 1, z_1, z_0)
                    }
                }
                break
            }
            while b.controls[0].op == OP_ARM64_CM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int64(v_0.aux_int) != 0 {
                    break
                }
                let x = v_0.args[0]
                if x.op != OP_ARM64_AN_DCONST {
                    break
                }
                let c = aux_int_to_int64(x.aux_int)
                let y = x.args[0]
                if not (x.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARM64_TS_TCONST, types::type_flags)
                v0.aux_int = int64_to_aux_int(c)
                v0.add_arg(y)
                b.reset_with_control(BLOCK_ARM64_EQ, v0)
                return true
            }
            while b.controls[0].op == OP_ARM64_CMP_WCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let z = v_0.args[0]
                if z.op != OP_ARM64_AND {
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
                        let mutable v0 = b.new_value0(v_0.pos, OP_ARM64_TSTW, types::type_flags)
                        v0.add_arg2(x, y)
                        b.reset_with_control(BLOCK_ARM64_EQ, v0)
                        return true
                        (i0, z_0, z_1) = (i0 + 1, z_1, z_0)
                    }
                }
                break
            }
            while b.controls[0].op == OP_ARM64_CMP_WCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let x = v_0.args[0]
                if x.op != OP_ARM64_AN_DCONST {
                    break
                }
                let c = aux_int_to_int64(x.aux_int)
                let y = x.args[0]
                if not (x.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARM64_TST_WCONST, types::type_flags)
                v0.aux_int = int32_to_aux_int(c as int32)
                v0.add_arg(y)
                b.reset_with_control(BLOCK_ARM64_EQ, v0)
                return true
            }
            while b.controls[0].op == OP_ARM64_CM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int64(v_0.aux_int) != 0 {
                    break
                }
                let x = v_0.args[0]
                if x.op != OP_ARM64_AD_DCONST {
                    break
                }
                let c = aux_int_to_int64(x.aux_int)
                let y = x.args[0]
                if not (x.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARM64_CM_NCONST, types::type_flags)
                v0.aux_int = int64_to_aux_int(c)
                v0.add_arg(y)
                b.reset_with_control(BLOCK_ARM64_EQ, v0)
                return true
            }
            while b.controls[0].op == OP_ARM64_CMP_WCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let x = v_0.args[0]
                if x.op != OP_ARM64_AD_DCONST {
                    break
                }
                let c = aux_int_to_int64(x.aux_int)
                let y = x.args[0]
                if not (x.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARM64_CMN_WCONST, types::type_flags)
                v0.aux_int = int32_to_aux_int(c as int32)
                v0.add_arg(y)
                b.reset_with_control(BLOCK_ARM64_EQ, v0)
                return true
            }
            while b.controls[0].op == OP_ARM64_CM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int64(v_0.aux_int) != 0 {
                    break
                }
                let z = v_0.args[0]
                if z.op != OP_ARM64_ADD {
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
                        let mutable v0 = b.new_value0(v_0.pos, OP_ARM64_CMN, types::type_flags)
                        v0.add_arg2(x, y)
                        b.reset_with_control(BLOCK_ARM64_EQ, v0)
                        return true
                        (i0, z_0, z_1) = (i0 + 1, z_1, z_0)
                    }
                }
                break
            }
            while b.controls[0].op == OP_ARM64_CMP_WCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let z = v_0.args[0]
                if z.op != OP_ARM64_ADD {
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
                        let mutable v0 = b.new_value0(v_0.pos, OP_ARM64_CMNW, types::type_flags)
                        v0.add_arg2(x, y)
                        b.reset_with_control(BLOCK_ARM64_EQ, v0)
                        return true
                        (i0, z_0, z_1) = (i0 + 1, z_1, z_0)
                    }
                }
                break
            }
            while b.controls[0].op == OP_ARM64_CMP {
                let v_0 = b.controls[0]
                _ = v_0.args[1]
                let x = v_0.args[0]
                let z = v_0.args[1]
                if z.op != OP_ARM64_NEG {
                    break
                }
                let y = z.args[0]
                if not (z.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARM64_CMN, types::type_flags)
                v0.add_arg2(x, y)
                b.reset_with_control(BLOCK_ARM64_EQ, v0)
                return true
            }
            while b.controls[0].op == OP_ARM64_CMPW {
                let v_0 = b.controls[0]
                _ = v_0.args[1]
                let x = v_0.args[0]
                let z = v_0.args[1]
                if z.op != OP_ARM64_NEG {
                    break
                }
                let y = z.args[0]
                if not (z.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARM64_CMNW, types::type_flags)
                v0.add_arg2(x, y)
                b.reset_with_control(BLOCK_ARM64_EQ, v0)
                return true
            }
            while b.controls[0].op == OP_ARM64_CM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int64(v_0.aux_int) != 0 {
                    break
                }
                let x = v_0.args[0]
                b.reset_with_control(BLOCK_ARM64_Z, x)
                return true
            }
            while b.controls[0].op == OP_ARM64_CMP_WCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let x = v_0.args[0]
                b.reset_with_control(BLOCK_ARM64_ZW, x)
                return true
            }
            while b.controls[0].op == OP_ARM64_CM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int64(v_0.aux_int) != 0 {
                    break
                }
                let z = v_0.args[0]
                if z.op != OP_ARM64_MADD {
                    break
                }
                let y = z.args[2]
                let a = z.args[0]
                let x = z.args[1]
                if not (z.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARM64_CMN, types::type_flags)
                let mutable v1 = b.new_value0(v_0.pos, OP_ARM64_MUL, x.type)
                v1.add_arg2(x, y)
                v0.add_arg2(a, v1)
                b.reset_with_control(BLOCK_ARM64_EQ, v0)
                return true
            }
            while b.controls[0].op == OP_ARM64_CM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int64(v_0.aux_int) != 0 {
                    break
                }
                let z = v_0.args[0]
                if z.op != OP_ARM64_MSUB {
                    break
                }
                let y = z.args[2]
                let a = z.args[0]
                let x = z.args[1]
                if not (z.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARM64_CMP, types::type_flags)
                let mutable v1 = b.new_value0(v_0.pos, OP_ARM64_MUL, x.type)
                v1.add_arg2(x, y)
                v0.add_arg2(a, v1)
                b.reset_with_control(BLOCK_ARM64_EQ, v0)
                return true
            }
            while b.controls[0].op == OP_ARM64_CMP_WCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let z = v_0.args[0]
                if z.op != OP_ARM64_MADDW {
                    break
                }
                let y = z.args[2]
                let a = z.args[0]
                let x = z.args[1]
                if not (z.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARM64_CMNW, types::type_flags)
                let mutable v1 = b.new_value0(v_0.pos, OP_ARM64_MULW, x.type)
                v1.add_arg2(x, y)
                v0.add_arg2(a, v1)
                b.reset_with_control(BLOCK_ARM64_EQ, v0)
                return true
            }
            while b.controls[0].op == OP_ARM64_CMP_WCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let z = v_0.args[0]
                if z.op != OP_ARM64_MSUBW {
                    break
                }
                let y = z.args[2]
                let a = z.args[0]
                let x = z.args[1]
                if not (z.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARM64_CMPW, types::type_flags)
                let mutable v1 = b.new_value0(v_0.pos, OP_ARM64_MULW, x.type)
                v1.add_arg2(x, y)
                v0.add_arg2(a, v1)
                b.reset_with_control(BLOCK_ARM64_EQ, v0)
                return true
            }
            while b.controls[0].op == OP_ARM64_TS_TCONST {
                let v_0 = b.controls[0]
                let c = aux_int_to_int64(v_0.aux_int)
                let x = v_0.args[0]
                if not one_bit(c) {
                    break
                }
                b.reset_with_control(BLOCK_ARM64_TBZ, x)
                b.aux_int = int64_to_aux_int(ntz64(c) as int64)
                return true
            }
            while b.controls[0].op == OP_ARM64_TST_WCONST {
                let v_0 = b.controls[0]
                let c = aux_int_to_int32(v_0.aux_int)
                let x = v_0.args[0]
                if not one_bit(c as uint32 as int64) {
                    break
                }
                b.reset_with_control(BLOCK_ARM64_TBZ, x)
                b.aux_int = int64_to_aux_int(ntz64(c as uint32 as int64) as int64)
                return true
            }
            while b.controls[0].op == OP_ARM64_FLAG_CONSTANT {
                let v_0 = b.controls[0]
                let fc = aux_int_to_flag_constant(v_0.aux_int)
                if not fc.eq() {
                    break
                }
                b.reset(BLOCK_FIRST)
                return true
            }
            while b.controls[0].op == OP_ARM64_FLAG_CONSTANT {
                let v_0 = b.controls[0]
                let fc = aux_int_to_flag_constant(v_0.aux_int)
                if not (not fc.eq()) {
                    break
                }
                b.reset(BLOCK_FIRST)
                b.swap_successors()
                return true
            }
            while b.controls[0].op == OP_ARM64_INVERT_FLAGS {
                let v_0 = b.controls[0]
                let cmp = v_0.args[0]
                b.reset_with_control(BLOCK_ARM64_EQ, cmp)
                return true
            }
        }
        BLOCK_ARM64_FGE => {
            while b.controls[0].op == OP_ARM64_INVERT_FLAGS {
                let v_0 = b.controls[0]
                let cmp = v_0.args[0]
                b.reset_with_control(BLOCK_ARM64_FLE, cmp)
                return true
            }
        }
        BLOCK_ARM64_FGT => {
            while b.controls[0].op == OP_ARM64_INVERT_FLAGS {
                let v_0 = b.controls[0]
                let cmp = v_0.args[0]
                b.reset_with_control(BLOCK_ARM64_FLT, cmp)
                return true
            }
        }
        BLOCK_ARM64_FLE => {
            while b.controls[0].op == OP_ARM64_INVERT_FLAGS {
                let v_0 = b.controls[0]
                let cmp = v_0.args[0]
                b.reset_with_control(BLOCK_ARM64_FGE, cmp)
                return true
            }
        }
        BLOCK_ARM64_FLT => {
            while b.controls[0].op == OP_ARM64_INVERT_FLAGS {
                let v_0 = b.controls[0]
                let cmp = v_0.args[0]
                b.reset_with_control(BLOCK_ARM64_FGT, cmp)
                return true
            }
        }
        BLOCK_ARM64_GE => {
            while b.controls[0].op == OP_ARM64_CM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int64(v_0.aux_int) != 0 {
                    break
                }
                let z = v_0.args[0]
                if z.op != OP_ARM64_AND {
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
                        let mutable v0 = b.new_value0(v_0.pos, OP_ARM64_TST, types::type_flags)
                        v0.add_arg2(x, y)
                        b.reset_with_control(BLOCK_ARM64_GE, v0)
                        return true
                        (i0, z_0, z_1) = (i0 + 1, z_1, z_0)
                    }
                }
                break
            }
            while b.controls[0].op == OP_ARM64_CM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int64(v_0.aux_int) != 0 {
                    break
                }
                let x = v_0.args[0]
                if x.op != OP_ARM64_AN_DCONST {
                    break
                }
                let c = aux_int_to_int64(x.aux_int)
                let y = x.args[0]
                if not (x.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARM64_TS_TCONST, types::type_flags)
                v0.aux_int = int64_to_aux_int(c)
                v0.add_arg(y)
                b.reset_with_control(BLOCK_ARM64_GE, v0)
                return true
            }
            while b.controls[0].op == OP_ARM64_CMP_WCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let z = v_0.args[0]
                if z.op != OP_ARM64_AND {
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
                        let mutable v0 = b.new_value0(v_0.pos, OP_ARM64_TSTW, types::type_flags)
                        v0.add_arg2(x, y)
                        b.reset_with_control(BLOCK_ARM64_GE, v0)
                        return true
                        (i0, z_0, z_1) = (i0 + 1, z_1, z_0)
                    }
                }
                break
            }
            while b.controls[0].op == OP_ARM64_CMP_WCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let x = v_0.args[0]
                if x.op != OP_ARM64_AN_DCONST {
                    break
                }
                let c = aux_int_to_int64(x.aux_int)
                let y = x.args[0]
                if not (x.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARM64_TST_WCONST, types::type_flags)
                v0.aux_int = int32_to_aux_int(c as int32)
                v0.add_arg(y)
                b.reset_with_control(BLOCK_ARM64_GE, v0)
                return true
            }
            while b.controls[0].op == OP_ARM64_CM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int64(v_0.aux_int) != 0 {
                    break
                }
                let x = v_0.args[0]
                if x.op != OP_ARM64_AD_DCONST {
                    break
                }
                let c = aux_int_to_int64(x.aux_int)
                let y = x.args[0]
                if not (x.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARM64_CM_NCONST, types::type_flags)
                v0.aux_int = int64_to_aux_int(c)
                v0.add_arg(y)
                b.reset_with_control(BLOCK_ARM64_G_ENOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARM64_CMP_WCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let x = v_0.args[0]
                if x.op != OP_ARM64_AD_DCONST {
                    break
                }
                let c = aux_int_to_int64(x.aux_int)
                let y = x.args[0]
                if not (x.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARM64_CMN_WCONST, types::type_flags)
                v0.aux_int = int32_to_aux_int(c as int32)
                v0.add_arg(y)
                b.reset_with_control(BLOCK_ARM64_G_ENOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARM64_CM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int64(v_0.aux_int) != 0 {
                    break
                }
                let z = v_0.args[0]
                if z.op != OP_ARM64_ADD {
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
                        let mutable v0 = b.new_value0(v_0.pos, OP_ARM64_CMN, types::type_flags)
                        v0.add_arg2(x, y)
                        b.reset_with_control(BLOCK_ARM64_G_ENOOV, v0)
                        return true
                        (i0, z_0, z_1) = (i0 + 1, z_1, z_0)
                    }
                }
                break
            }
            while b.controls[0].op == OP_ARM64_CMP_WCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let z = v_0.args[0]
                if z.op != OP_ARM64_ADD {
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
                        let mutable v0 = b.new_value0(v_0.pos, OP_ARM64_CMNW, types::type_flags)
                        v0.add_arg2(x, y)
                        b.reset_with_control(BLOCK_ARM64_G_ENOOV, v0)
                        return true
                        (i0, z_0, z_1) = (i0 + 1, z_1, z_0)
                    }
                }
                break
            }
            while b.controls[0].op == OP_ARM64_CM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int64(v_0.aux_int) != 0 {
                    break
                }
                let z = v_0.args[0]
                if z.op != OP_ARM64_MADD {
                    break
                }
                let y = z.args[2]
                let a = z.args[0]
                let x = z.args[1]
                if not (z.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARM64_CMN, types::type_flags)
                let mutable v1 = b.new_value0(v_0.pos, OP_ARM64_MUL, x.type)
                v1.add_arg2(x, y)
                v0.add_arg2(a, v1)
                b.reset_with_control(BLOCK_ARM64_G_ENOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARM64_CM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int64(v_0.aux_int) != 0 {
                    break
                }
                let z = v_0.args[0]
                if z.op != OP_ARM64_MSUB {
                    break
                }
                let y = z.args[2]
                let a = z.args[0]
                let x = z.args[1]
                if not (z.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARM64_CMP, types::type_flags)
                let mutable v1 = b.new_value0(v_0.pos, OP_ARM64_MUL, x.type)
                v1.add_arg2(x, y)
                v0.add_arg2(a, v1)
                b.reset_with_control(BLOCK_ARM64_G_ENOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARM64_CMP_WCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let z = v_0.args[0]
                if z.op != OP_ARM64_MADDW {
                    break
                }
                let y = z.args[2]
                let a = z.args[0]
                let x = z.args[1]
                if not (z.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARM64_CMNW, types::type_flags)
                let mutable v1 = b.new_value0(v_0.pos, OP_ARM64_MULW, x.type)
                v1.add_arg2(x, y)
                v0.add_arg2(a, v1)
                b.reset_with_control(BLOCK_ARM64_G_ENOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARM64_CMP_WCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let z = v_0.args[0]
                if z.op != OP_ARM64_MSUBW {
                    break
                }
                let y = z.args[2]
                let a = z.args[0]
                let x = z.args[1]
                if not (z.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARM64_CMPW, types::type_flags)
                let mutable v1 = b.new_value0(v_0.pos, OP_ARM64_MULW, x.type)
                v1.add_arg2(x, y)
                v0.add_arg2(a, v1)
                b.reset_with_control(BLOCK_ARM64_G_ENOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARM64_CMP_WCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let x = v_0.args[0]
                b.reset_with_control(BLOCK_ARM64_TBZ, x)
                b.aux_int = int64_to_aux_int(31)
                return true
            }
            while b.controls[0].op == OP_ARM64_CM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int64(v_0.aux_int) != 0 {
                    break
                }
                let x = v_0.args[0]
                b.reset_with_control(BLOCK_ARM64_TBZ, x)
                b.aux_int = int64_to_aux_int(63)
                return true
            }
            while b.controls[0].op == OP_ARM64_FLAG_CONSTANT {
                let v_0 = b.controls[0]
                let fc = aux_int_to_flag_constant(v_0.aux_int)
                if not fc.ge() {
                    break
                }
                b.reset(BLOCK_FIRST)
                return true
            }
            while b.controls[0].op == OP_ARM64_FLAG_CONSTANT {
                let v_0 = b.controls[0]
                let fc = aux_int_to_flag_constant(v_0.aux_int)
                if not (not fc.ge()) {
                    break
                }
                b.reset(BLOCK_FIRST)
                b.swap_successors()
                return true
            }
            while b.controls[0].op == OP_ARM64_INVERT_FLAGS {
                let v_0 = b.controls[0]
                let cmp = v_0.args[0]
                b.reset_with_control(BLOCK_ARM64_LE, cmp)
                return true
            }
        }
        BLOCK_ARM64_G_ENOOV => {
            while b.controls[0].op == OP_ARM64_FLAG_CONSTANT {
                let v_0 = b.controls[0]
                let fc = aux_int_to_flag_constant(v_0.aux_int)
                if not fc.ge_noov() {
                    break
                }
                b.reset(BLOCK_FIRST)
                return true
            }
            while b.controls[0].op == OP_ARM64_FLAG_CONSTANT {
                let v_0 = b.controls[0]
                let fc = aux_int_to_flag_constant(v_0.aux_int)
                if not (not fc.ge_noov()) {
                    break
                }
                b.reset(BLOCK_FIRST)
                b.swap_successors()
                return true
            }
            while b.controls[0].op == OP_ARM64_INVERT_FLAGS {
                let v_0 = b.controls[0]
                let cmp = v_0.args[0]
                b.reset_with_control(BLOCK_ARM64_L_ENOOV, cmp)
                return true
            }
        }
        BLOCK_ARM64_GT => {
            while b.controls[0].op == OP_ARM64_CM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int64(v_0.aux_int) != 0 {
                    break
                }
                let z = v_0.args[0]
                if z.op != OP_ARM64_AND {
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
                        let mutable v0 = b.new_value0(v_0.pos, OP_ARM64_TST, types::type_flags)
                        v0.add_arg2(x, y)
                        b.reset_with_control(BLOCK_ARM64_GT, v0)
                        return true
                        (i0, z_0, z_1) = (i0 + 1, z_1, z_0)
                    }
                }
                break
            }
            while b.controls[0].op == OP_ARM64_CM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int64(v_0.aux_int) != 0 {
                    break
                }
                let x = v_0.args[0]
                if x.op != OP_ARM64_AN_DCONST {
                    break
                }
                let c = aux_int_to_int64(x.aux_int)
                let y = x.args[0]
                if not (x.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARM64_TS_TCONST, types::type_flags)
                v0.aux_int = int64_to_aux_int(c)
                v0.add_arg(y)
                b.reset_with_control(BLOCK_ARM64_GT, v0)
                return true
            }
            while b.controls[0].op == OP_ARM64_CMP_WCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let z = v_0.args[0]
                if z.op != OP_ARM64_AND {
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
                        let mutable v0 = b.new_value0(v_0.pos, OP_ARM64_TSTW, types::type_flags)
                        v0.add_arg2(x, y)
                        b.reset_with_control(BLOCK_ARM64_GT, v0)
                        return true
                        (i0, z_0, z_1) = (i0 + 1, z_1, z_0)
                    }
                }
                break
            }
            while b.controls[0].op == OP_ARM64_CMP_WCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let x = v_0.args[0]
                if x.op != OP_ARM64_AN_DCONST {
                    break
                }
                let c = aux_int_to_int64(x.aux_int)
                let y = x.args[0]
                if not (x.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARM64_TST_WCONST, types::type_flags)
                v0.aux_int = int32_to_aux_int(c as int32)
                v0.add_arg(y)
                b.reset_with_control(BLOCK_ARM64_GT, v0)
                return true
            }
            while b.controls[0].op == OP_ARM64_CM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int64(v_0.aux_int) != 0 {
                    break
                }
                let x = v_0.args[0]
                if x.op != OP_ARM64_AD_DCONST {
                    break
                }
                let c = aux_int_to_int64(x.aux_int)
                let y = x.args[0]
                if not (x.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARM64_CM_NCONST, types::type_flags)
                v0.aux_int = int64_to_aux_int(c)
                v0.add_arg(y)
                b.reset_with_control(BLOCK_ARM64_G_TNOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARM64_CMP_WCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let x = v_0.args[0]
                if x.op != OP_ARM64_AD_DCONST {
                    break
                }
                let c = aux_int_to_int64(x.aux_int)
                let y = x.args[0]
                if not (x.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARM64_CMN_WCONST, types::type_flags)
                v0.aux_int = int32_to_aux_int(c as int32)
                v0.add_arg(y)
                b.reset_with_control(BLOCK_ARM64_G_TNOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARM64_CM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int64(v_0.aux_int) != 0 {
                    break
                }
                let z = v_0.args[0]
                if z.op != OP_ARM64_ADD {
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
                        let mutable v0 = b.new_value0(v_0.pos, OP_ARM64_CMN, types::type_flags)
                        v0.add_arg2(x, y)
                        b.reset_with_control(BLOCK_ARM64_G_TNOOV, v0)
                        return true
                        (i0, z_0, z_1) = (i0 + 1, z_1, z_0)
                    }
                }
                break
            }
            while b.controls[0].op == OP_ARM64_CMP_WCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let z = v_0.args[0]
                if z.op != OP_ARM64_ADD {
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
                        let mutable v0 = b.new_value0(v_0.pos, OP_ARM64_CMNW, types::type_flags)
                        v0.add_arg2(x, y)
                        b.reset_with_control(BLOCK_ARM64_G_TNOOV, v0)
                        return true
                        (i0, z_0, z_1) = (i0 + 1, z_1, z_0)
                    }
                }
                break
            }
            while b.controls[0].op == OP_ARM64_CM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int64(v_0.aux_int) != 0 {
                    break
                }
                let z = v_0.args[0]
                if z.op != OP_ARM64_MADD {
                    break
                }
                let y = z.args[2]
                let a = z.args[0]
                let x = z.args[1]
                if not (z.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARM64_CMN, types::type_flags)
                let mutable v1 = b.new_value0(v_0.pos, OP_ARM64_MUL, x.type)
                v1.add_arg2(x, y)
                v0.add_arg2(a, v1)
                b.reset_with_control(BLOCK_ARM64_G_TNOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARM64_CM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int64(v_0.aux_int) != 0 {
                    break
                }
                let z = v_0.args[0]
                if z.op != OP_ARM64_MSUB {
                    break
                }
                let y = z.args[2]
                let a = z.args[0]
                let x = z.args[1]
                if not (z.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARM64_CMP, types::type_flags)
                let mutable v1 = b.new_value0(v_0.pos, OP_ARM64_MUL, x.type)
                v1.add_arg2(x, y)
                v0.add_arg2(a, v1)
                b.reset_with_control(BLOCK_ARM64_G_TNOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARM64_CMP_WCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let z = v_0.args[0]
                if z.op != OP_ARM64_MADDW {
                    break
                }
                let y = z.args[2]
                let a = z.args[0]
                let x = z.args[1]
                if not (z.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARM64_CMNW, types::type_flags)
                let mutable v1 = b.new_value0(v_0.pos, OP_ARM64_MULW, x.type)
                v1.add_arg2(x, y)
                v0.add_arg2(a, v1)
                b.reset_with_control(BLOCK_ARM64_G_TNOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARM64_CMP_WCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let z = v_0.args[0]
                if z.op != OP_ARM64_MSUBW {
                    break
                }
                let y = z.args[2]
                let a = z.args[0]
                let x = z.args[1]
                if not (z.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARM64_CMPW, types::type_flags)
                let mutable v1 = b.new_value0(v_0.pos, OP_ARM64_MULW, x.type)
                v1.add_arg2(x, y)
                v0.add_arg2(a, v1)
                b.reset_with_control(BLOCK_ARM64_G_TNOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARM64_FLAG_CONSTANT {
                let v_0 = b.controls[0]
                let fc = aux_int_to_flag_constant(v_0.aux_int)
                if not fc.gt() {
                    break
                }
                b.reset(BLOCK_FIRST)
                return true
            }
            while b.controls[0].op == OP_ARM64_FLAG_CONSTANT {
                let v_0 = b.controls[0]
                let fc = aux_int_to_flag_constant(v_0.aux_int)
                if not (not fc.gt()) {
                    break
                }
                b.reset(BLOCK_FIRST)
                b.swap_successors()
                return true
            }
            while b.controls[0].op == OP_ARM64_INVERT_FLAGS {
                let v_0 = b.controls[0]
                let cmp = v_0.args[0]
                b.reset_with_control(BLOCK_ARM64_LT, cmp)
                return true
            }
        }
        BLOCK_ARM64_G_TNOOV => {
            while b.controls[0].op == OP_ARM64_FLAG_CONSTANT {
                let v_0 = b.controls[0]
                let fc = aux_int_to_flag_constant(v_0.aux_int)
                if not fc.gt_noov() {
                    break
                }
                b.reset(BLOCK_FIRST)
                return true
            }
            while b.controls[0].op == OP_ARM64_FLAG_CONSTANT {
                let v_0 = b.controls[0]
                let fc = aux_int_to_flag_constant(v_0.aux_int)
                if not (not fc.gt_noov()) {
                    break
                }
                b.reset(BLOCK_FIRST)
                b.swap_successors()
                return true
            }
            while b.controls[0].op == OP_ARM64_INVERT_FLAGS {
                let v_0 = b.controls[0]
                let cmp = v_0.args[0]
                b.reset_with_control(BLOCK_ARM64_L_TNOOV, cmp)
                return true
            }
        }
        BLOCK_IF => {
            while b.controls[0].op == OP_ARM64_EQUAL {
                let v_0 = b.controls[0]
                let cc = v_0.args[0]
                b.reset_with_control(BLOCK_ARM64_EQ, cc)
                return true
            }
            while b.controls[0].op == OP_ARM64_NOT_EQUAL {
                let v_0 = b.controls[0]
                let cc = v_0.args[0]
                b.reset_with_control(BLOCK_ARM64_NE, cc)
                return true
            }
            while b.controls[0].op == OP_ARM64_LESS_THAN {
                let v_0 = b.controls[0]
                let cc = v_0.args[0]
                b.reset_with_control(BLOCK_ARM64_LT, cc)
                return true
            }
            while b.controls[0].op == OP_ARM64_LESS_THAN_U {
                let v_0 = b.controls[0]
                let cc = v_0.args[0]
                b.reset_with_control(BLOCK_ARM64_ULT, cc)
                return true
            }
            while b.controls[0].op == OP_ARM64_LESS_EQUAL {
                let v_0 = b.controls[0]
                let cc = v_0.args[0]
                b.reset_with_control(BLOCK_ARM64_LE, cc)
                return true
            }
            while b.controls[0].op == OP_ARM64_LESS_EQUAL_U {
                let v_0 = b.controls[0]
                let cc = v_0.args[0]
                b.reset_with_control(BLOCK_ARM64_ULE, cc)
                return true
            }
            while b.controls[0].op == OP_ARM64_GREATER_THAN {
                let v_0 = b.controls[0]
                let cc = v_0.args[0]
                b.reset_with_control(BLOCK_ARM64_GT, cc)
                return true
            }
            while b.controls[0].op == OP_ARM64_GREATER_THAN_U {
                let v_0 = b.controls[0]
                let cc = v_0.args[0]
                b.reset_with_control(BLOCK_ARM64_UGT, cc)
                return true
            }
            while b.controls[0].op == OP_ARM64_GREATER_EQUAL {
                let v_0 = b.controls[0]
                let cc = v_0.args[0]
                b.reset_with_control(BLOCK_ARM64_GE, cc)
                return true
            }
            while b.controls[0].op == OP_ARM64_GREATER_EQUAL_U {
                let v_0 = b.controls[0]
                let cc = v_0.args[0]
                b.reset_with_control(BLOCK_ARM64_UGE, cc)
                return true
            }
            while b.controls[0].op == OP_ARM64_LESS_THAN_F {
                let v_0 = b.controls[0]
                let cc = v_0.args[0]
                b.reset_with_control(BLOCK_ARM64_FLT, cc)
                return true
            }
            while b.controls[0].op == OP_ARM64_LESS_EQUAL_F {
                let v_0 = b.controls[0]
                let cc = v_0.args[0]
                b.reset_with_control(BLOCK_ARM64_FLE, cc)
                return true
            }
            while b.controls[0].op == OP_ARM64_GREATER_THAN_F {
                let v_0 = b.controls[0]
                let cc = v_0.args[0]
                b.reset_with_control(BLOCK_ARM64_FGT, cc)
                return true
            }
            while b.controls[0].op == OP_ARM64_GREATER_EQUAL_F {
                let v_0 = b.controls[0]
                let cc = v_0.args[0]
                b.reset_with_control(BLOCK_ARM64_FGE, cc)
                return true
            }
            loop {
                let cond = b.controls[0]
                b.reset_with_control(BLOCK_ARM64_TBNZ, cond)
                b.aux_int = int64_to_aux_int(0)
                return true
            }
        }
        BLOCK_JUMP_TABLE => {
            loop {
                let idx = b.controls[0]
                let mutable v0 = b.new_value0(b.pos, OP_ARM64_MOV_DADDR, typ.uintptr)
                v0.aux = sym_to_aux(make_jump_table_sym(b))
                let v1 = b.new_value0(b.pos, OP_SB, typ.uintptr)
                v0.add_arg(v1)
                b.reset_with_control2(BLOCK_ARM64_JUMPTABLE, idx, v0)
                b.aux = sym_to_aux(make_jump_table_sym(b))
                return true
            }
        }
        BLOCK_ARM64_LE => {
            while b.controls[0].op == OP_ARM64_CM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int64(v_0.aux_int) != 0 {
                    break
                }
                let z = v_0.args[0]
                if z.op != OP_ARM64_AND {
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
                        let mutable v0 = b.new_value0(v_0.pos, OP_ARM64_TST, types::type_flags)
                        v0.add_arg2(x, y)
                        b.reset_with_control(BLOCK_ARM64_LE, v0)
                        return true
                        (i0, z_0, z_1) = (i0 + 1, z_1, z_0)
                    }
                }
                break
            }
            while b.controls[0].op == OP_ARM64_CM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int64(v_0.aux_int) != 0 {
                    break
                }
                let x = v_0.args[0]
                if x.op != OP_ARM64_AN_DCONST {
                    break
                }
                let c = aux_int_to_int64(x.aux_int)
                let y = x.args[0]
                if not (x.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARM64_TS_TCONST, types::type_flags)
                v0.aux_int = int64_to_aux_int(c)
                v0.add_arg(y)
                b.reset_with_control(BLOCK_ARM64_LE, v0)
                return true
            }
            while b.controls[0].op == OP_ARM64_CMP_WCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let z = v_0.args[0]
                if z.op != OP_ARM64_AND {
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
                        let mutable v0 = b.new_value0(v_0.pos, OP_ARM64_TSTW, types::type_flags)
                        v0.add_arg2(x, y)
                        b.reset_with_control(BLOCK_ARM64_LE, v0)
                        return true
                        (i0, z_0, z_1) = (i0 + 1, z_1, z_0)
                    }
                }
                break
            }
            while b.controls[0].op == OP_ARM64_CMP_WCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let x = v_0.args[0]
                if x.op != OP_ARM64_AN_DCONST {
                    break
                }
                let c = aux_int_to_int64(x.aux_int)
                let y = x.args[0]
                if not (x.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARM64_TST_WCONST, types::type_flags)
                v0.aux_int = int32_to_aux_int(c as int32)
                v0.add_arg(y)
                b.reset_with_control(BLOCK_ARM64_LE, v0)
                return true
            }
            while b.controls[0].op == OP_ARM64_CM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int64(v_0.aux_int) != 0 {
                    break
                }
                let x = v_0.args[0]
                if x.op != OP_ARM64_AD_DCONST {
                    break
                }
                let c = aux_int_to_int64(x.aux_int)
                let y = x.args[0]
                if not (x.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARM64_CM_NCONST, types::type_flags)
                v0.aux_int = int64_to_aux_int(c)
                v0.add_arg(y)
                b.reset_with_control(BLOCK_ARM64_L_ENOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARM64_CMP_WCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let x = v_0.args[0]
                if x.op != OP_ARM64_AD_DCONST {
                    break
                }
                let c = aux_int_to_int64(x.aux_int)
                let y = x.args[0]
                if not (x.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARM64_CMN_WCONST, types::type_flags)
                v0.aux_int = int32_to_aux_int(c as int32)
                v0.add_arg(y)
                b.reset_with_control(BLOCK_ARM64_L_ENOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARM64_CM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int64(v_0.aux_int) != 0 {
                    break
                }
                let z = v_0.args[0]
                if z.op != OP_ARM64_ADD {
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
                        let mutable v0 = b.new_value0(v_0.pos, OP_ARM64_CMN, types::type_flags)
                        v0.add_arg2(x, y)
                        b.reset_with_control(BLOCK_ARM64_L_ENOOV, v0)
                        return true
                        (i0, z_0, z_1) = (i0 + 1, z_1, z_0)
                    }
                }
                break
            }
            while b.controls[0].op == OP_ARM64_CMP_WCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let z = v_0.args[0]
                if z.op != OP_ARM64_ADD {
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
                        let mutable v0 = b.new_value0(v_0.pos, OP_ARM64_CMNW, types::type_flags)
                        v0.add_arg2(x, y)
                        b.reset_with_control(BLOCK_ARM64_L_ENOOV, v0)
                        return true
                        (i0, z_0, z_1) = (i0 + 1, z_1, z_0)
                    }
                }
                break
            }
            while b.controls[0].op == OP_ARM64_CM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int64(v_0.aux_int) != 0 {
                    break
                }
                let z = v_0.args[0]
                if z.op != OP_ARM64_MADD {
                    break
                }
                let y = z.args[2]
                let a = z.args[0]
                let x = z.args[1]
                if not (z.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARM64_CMN, types::type_flags)
                let mutable v1 = b.new_value0(v_0.pos, OP_ARM64_MUL, x.type)
                v1.add_arg2(x, y)
                v0.add_arg2(a, v1)
                b.reset_with_control(BLOCK_ARM64_L_ENOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARM64_CM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int64(v_0.aux_int) != 0 {
                    break
                }
                let z = v_0.args[0]
                if z.op != OP_ARM64_MSUB {
                    break
                }
                let y = z.args[2]
                let a = z.args[0]
                let x = z.args[1]
                if not (z.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARM64_CMP, types::type_flags)
                let mutable v1 = b.new_value0(v_0.pos, OP_ARM64_MUL, x.type)
                v1.add_arg2(x, y)
                v0.add_arg2(a, v1)
                b.reset_with_control(BLOCK_ARM64_L_ENOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARM64_CMP_WCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let z = v_0.args[0]
                if z.op != OP_ARM64_MADDW {
                    break
                }
                let y = z.args[2]
                let a = z.args[0]
                let x = z.args[1]
                if not (z.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARM64_CMNW, types::type_flags)
                let mutable v1 = b.new_value0(v_0.pos, OP_ARM64_MULW, x.type)
                v1.add_arg2(x, y)
                v0.add_arg2(a, v1)
                b.reset_with_control(BLOCK_ARM64_L_ENOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARM64_CMP_WCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let z = v_0.args[0]
                if z.op != OP_ARM64_MSUBW {
                    break
                }
                let y = z.args[2]
                let a = z.args[0]
                let x = z.args[1]
                if not (z.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARM64_CMPW, types::type_flags)
                let mutable v1 = b.new_value0(v_0.pos, OP_ARM64_MULW, x.type)
                v1.add_arg2(x, y)
                v0.add_arg2(a, v1)
                b.reset_with_control(BLOCK_ARM64_L_ENOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARM64_FLAG_CONSTANT {
                let v_0 = b.controls[0]
                let fc = aux_int_to_flag_constant(v_0.aux_int)
                if not fc.le() {
                    break
                }
                b.reset(BLOCK_FIRST)
                return true
            }
            while b.controls[0].op == OP_ARM64_FLAG_CONSTANT {
                let v_0 = b.controls[0]
                let fc = aux_int_to_flag_constant(v_0.aux_int)
                if not (not fc.le()) {
                    break
                }
                b.reset(BLOCK_FIRST)
                b.swap_successors()
                return true
            }
            while b.controls[0].op == OP_ARM64_INVERT_FLAGS {
                let v_0 = b.controls[0]
                let cmp = v_0.args[0]
                b.reset_with_control(BLOCK_ARM64_GE, cmp)
                return true
            }
        }
        BLOCK_ARM64_L_ENOOV => {
            while b.controls[0].op == OP_ARM64_FLAG_CONSTANT {
                let v_0 = b.controls[0]
                let fc = aux_int_to_flag_constant(v_0.aux_int)
                if not fc.le_noov() {
                    break
                }
                b.reset(BLOCK_FIRST)
                return true
            }
            while b.controls[0].op == OP_ARM64_FLAG_CONSTANT {
                let v_0 = b.controls[0]
                let fc = aux_int_to_flag_constant(v_0.aux_int)
                if not (not fc.le_noov()) {
                    break
                }
                b.reset(BLOCK_FIRST)
                b.swap_successors()
                return true
            }
            while b.controls[0].op == OP_ARM64_INVERT_FLAGS {
                let v_0 = b.controls[0]
                let cmp = v_0.args[0]
                b.reset_with_control(BLOCK_ARM64_G_ENOOV, cmp)
                return true
            }
        }
        BLOCK_ARM64_LT => {
            while b.controls[0].op == OP_ARM64_CM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int64(v_0.aux_int) != 0 {
                    break
                }
                let z = v_0.args[0]
                if z.op != OP_ARM64_AND {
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
                        let mutable v0 = b.new_value0(v_0.pos, OP_ARM64_TST, types::type_flags)
                        v0.add_arg2(x, y)
                        b.reset_with_control(BLOCK_ARM64_LT, v0)
                        return true
                        (i0, z_0, z_1) = (i0 + 1, z_1, z_0)
                    }
                }
                break
            }
            while b.controls[0].op == OP_ARM64_CM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int64(v_0.aux_int) != 0 {
                    break
                }
                let x = v_0.args[0]
                if x.op != OP_ARM64_AN_DCONST {
                    break
                }
                let c = aux_int_to_int64(x.aux_int)
                let y = x.args[0]
                if not (x.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARM64_TS_TCONST, types::type_flags)
                v0.aux_int = int64_to_aux_int(c)
                v0.add_arg(y)
                b.reset_with_control(BLOCK_ARM64_LT, v0)
                return true
            }
            while b.controls[0].op == OP_ARM64_CMP_WCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let z = v_0.args[0]
                if z.op != OP_ARM64_AND {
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
                        let mutable v0 = b.new_value0(v_0.pos, OP_ARM64_TSTW, types::type_flags)
                        v0.add_arg2(x, y)
                        b.reset_with_control(BLOCK_ARM64_LT, v0)
                        return true
                        (i0, z_0, z_1) = (i0 + 1, z_1, z_0)
                    }
                }
                break
            }
            while b.controls[0].op == OP_ARM64_CMP_WCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let x = v_0.args[0]
                if x.op != OP_ARM64_AN_DCONST {
                    break
                }
                let c = aux_int_to_int64(x.aux_int)
                let y = x.args[0]
                if not (x.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARM64_TST_WCONST, types::type_flags)
                v0.aux_int = int32_to_aux_int(c as int32)
                v0.add_arg(y)
                b.reset_with_control(BLOCK_ARM64_LT, v0)
                return true
            }
            while b.controls[0].op == OP_ARM64_CM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int64(v_0.aux_int) != 0 {
                    break
                }
                let x = v_0.args[0]
                if x.op != OP_ARM64_AD_DCONST {
                    break
                }
                let c = aux_int_to_int64(x.aux_int)
                let y = x.args[0]
                if not (x.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARM64_CM_NCONST, types::type_flags)
                v0.aux_int = int64_to_aux_int(c)
                v0.add_arg(y)
                b.reset_with_control(BLOCK_ARM64_L_TNOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARM64_CMP_WCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let x = v_0.args[0]
                if x.op != OP_ARM64_AD_DCONST {
                    break
                }
                let c = aux_int_to_int64(x.aux_int)
                let y = x.args[0]
                if not (x.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARM64_CMN_WCONST, types::type_flags)
                v0.aux_int = int32_to_aux_int(c as int32)
                v0.add_arg(y)
                b.reset_with_control(BLOCK_ARM64_L_TNOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARM64_CM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int64(v_0.aux_int) != 0 {
                    break
                }
                let z = v_0.args[0]
                if z.op != OP_ARM64_ADD {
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
                        let mutable v0 = b.new_value0(v_0.pos, OP_ARM64_CMN, types::type_flags)
                        v0.add_arg2(x, y)
                        b.reset_with_control(BLOCK_ARM64_L_TNOOV, v0)
                        return true
                        (i0, z_0, z_1) = (i0 + 1, z_1, z_0)
                    }
                }
                break
            }
            while b.controls[0].op == OP_ARM64_CMP_WCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let z = v_0.args[0]
                if z.op != OP_ARM64_ADD {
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
                        let mutable v0 = b.new_value0(v_0.pos, OP_ARM64_CMNW, types::type_flags)
                        v0.add_arg2(x, y)
                        b.reset_with_control(BLOCK_ARM64_L_TNOOV, v0)
                        return true
                        (i0, z_0, z_1) = (i0 + 1, z_1, z_0)
                    }
                }
                break
            }
            while b.controls[0].op == OP_ARM64_CM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int64(v_0.aux_int) != 0 {
                    break
                }
                let z = v_0.args[0]
                if z.op != OP_ARM64_MADD {
                    break
                }
                let y = z.args[2]
                let a = z.args[0]
                let x = z.args[1]
                if not (z.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARM64_CMN, types::type_flags)
                let mutable v1 = b.new_value0(v_0.pos, OP_ARM64_MUL, x.type)
                v1.add_arg2(x, y)
                v0.add_arg2(a, v1)
                b.reset_with_control(BLOCK_ARM64_L_TNOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARM64_CM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int64(v_0.aux_int) != 0 {
                    break
                }
                let z = v_0.args[0]
                if z.op != OP_ARM64_MSUB {
                    break
                }
                let y = z.args[2]
                let a = z.args[0]
                let x = z.args[1]
                if not (z.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARM64_CMP, types::type_flags)
                let mutable v1 = b.new_value0(v_0.pos, OP_ARM64_MUL, x.type)
                v1.add_arg2(x, y)
                v0.add_arg2(a, v1)
                b.reset_with_control(BLOCK_ARM64_L_TNOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARM64_CMP_WCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let z = v_0.args[0]
                if z.op != OP_ARM64_MADDW {
                    break
                }
                let y = z.args[2]
                let a = z.args[0]
                let x = z.args[1]
                if not (z.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARM64_CMNW, types::type_flags)
                let mutable v1 = b.new_value0(v_0.pos, OP_ARM64_MULW, x.type)
                v1.add_arg2(x, y)
                v0.add_arg2(a, v1)
                b.reset_with_control(BLOCK_ARM64_L_TNOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARM64_CMP_WCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let z = v_0.args[0]
                if z.op != OP_ARM64_MSUBW {
                    break
                }
                let y = z.args[2]
                let a = z.args[0]
                let x = z.args[1]
                if not (z.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARM64_CMPW, types::type_flags)
                let mutable v1 = b.new_value0(v_0.pos, OP_ARM64_MULW, x.type)
                v1.add_arg2(x, y)
                v0.add_arg2(a, v1)
                b.reset_with_control(BLOCK_ARM64_L_TNOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARM64_CMP_WCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let x = v_0.args[0]
                b.reset_with_control(BLOCK_ARM64_TBNZ, x)
                b.aux_int = int64_to_aux_int(31)
                return true
            }
            while b.controls[0].op == OP_ARM64_CM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int64(v_0.aux_int) != 0 {
                    break
                }
                let x = v_0.args[0]
                b.reset_with_control(BLOCK_ARM64_TBNZ, x)
                b.aux_int = int64_to_aux_int(63)
                return true
            }
            while b.controls[0].op == OP_ARM64_FLAG_CONSTANT {
                let v_0 = b.controls[0]
                let fc = aux_int_to_flag_constant(v_0.aux_int)
                if not fc.lt() {
                    break
                }
                b.reset(BLOCK_FIRST)
                return true
            }
            while b.controls[0].op == OP_ARM64_FLAG_CONSTANT {
                let v_0 = b.controls[0]
                let fc = aux_int_to_flag_constant(v_0.aux_int)
                if not (not fc.lt()) {
                    break
                }
                b.reset(BLOCK_FIRST)
                b.swap_successors()
                return true
            }
            while b.controls[0].op == OP_ARM64_INVERT_FLAGS {
                let v_0 = b.controls[0]
                let cmp = v_0.args[0]
                b.reset_with_control(BLOCK_ARM64_GT, cmp)
                return true
            }
        }
        BLOCK_ARM64_L_TNOOV => {
            while b.controls[0].op == OP_ARM64_FLAG_CONSTANT {
                let v_0 = b.controls[0]
                let fc = aux_int_to_flag_constant(v_0.aux_int)
                if not fc.lt_noov() {
                    break
                }
                b.reset(BLOCK_FIRST)
                return true
            }
            while b.controls[0].op == OP_ARM64_FLAG_CONSTANT {
                let v_0 = b.controls[0]
                let fc = aux_int_to_flag_constant(v_0.aux_int)
                if not (not fc.lt_noov()) {
                    break
                }
                b.reset(BLOCK_FIRST)
                b.swap_successors()
                return true
            }
            while b.controls[0].op == OP_ARM64_INVERT_FLAGS {
                let v_0 = b.controls[0]
                let cmp = v_0.args[0]
                b.reset_with_control(BLOCK_ARM64_G_TNOOV, cmp)
                return true
            }
        }
        BLOCK_ARM64_NE => {
            while b.controls[0].op == OP_ARM64_CM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int64(v_0.aux_int) != 0 {
                    break
                }
                let z = v_0.args[0]
                if z.op != OP_ARM64_AND {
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
                        let mutable v0 = b.new_value0(v_0.pos, OP_ARM64_TST, types::type_flags)
                        v0.add_arg2(x, y)
                        b.reset_with_control(BLOCK_ARM64_NE, v0)
                        return true
                        (i0, z_0, z_1) = (i0 + 1, z_1, z_0)
                    }
                }
                break
            }
            while b.controls[0].op == OP_ARM64_CM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int64(v_0.aux_int) != 0 {
                    break
                }
                let x = v_0.args[0]
                if x.op != OP_ARM64_AN_DCONST {
                    break
                }
                let c = aux_int_to_int64(x.aux_int)
                let y = x.args[0]
                if not (x.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARM64_TS_TCONST, types::type_flags)
                v0.aux_int = int64_to_aux_int(c)
                v0.add_arg(y)
                b.reset_with_control(BLOCK_ARM64_NE, v0)
                return true
            }
            while b.controls[0].op == OP_ARM64_CMP_WCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let z = v_0.args[0]
                if z.op != OP_ARM64_AND {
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
                        let mutable v0 = b.new_value0(v_0.pos, OP_ARM64_TSTW, types::type_flags)
                        v0.add_arg2(x, y)
                        b.reset_with_control(BLOCK_ARM64_NE, v0)
                        return true
                        (i0, z_0, z_1) = (i0 + 1, z_1, z_0)
                    }
                }
                break
            }
            while b.controls[0].op == OP_ARM64_CMP_WCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let x = v_0.args[0]
                if x.op != OP_ARM64_AN_DCONST {
                    break
                }
                let c = aux_int_to_int64(x.aux_int)
                let y = x.args[0]
                if not (x.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARM64_TST_WCONST, types::type_flags)
                v0.aux_int = int32_to_aux_int(c as int32)
                v0.add_arg(y)
                b.reset_with_control(BLOCK_ARM64_NE, v0)
                return true
            }
            while b.controls[0].op == OP_ARM64_CM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int64(v_0.aux_int) != 0 {
                    break
                }
                let x = v_0.args[0]
                if x.op != OP_ARM64_AD_DCONST {
                    break
                }
                let c = aux_int_to_int64(x.aux_int)
                let y = x.args[0]
                if not (x.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARM64_CM_NCONST, types::type_flags)
                v0.aux_int = int64_to_aux_int(c)
                v0.add_arg(y)
                b.reset_with_control(BLOCK_ARM64_NE, v0)
                return true
            }
            while b.controls[0].op == OP_ARM64_CMP_WCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let x = v_0.args[0]
                if x.op != OP_ARM64_AD_DCONST {
                    break
                }
                let c = aux_int_to_int64(x.aux_int)
                let y = x.args[0]
                if not (x.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARM64_CMN_WCONST, types::type_flags)
                v0.aux_int = int32_to_aux_int(c as int32)
                v0.add_arg(y)
                b.reset_with_control(BLOCK_ARM64_NE, v0)
                return true
            }
            while b.controls[0].op == OP_ARM64_CM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int64(v_0.aux_int) != 0 {
                    break
                }
                let z = v_0.args[0]
                if z.op != OP_ARM64_ADD {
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
                        let mutable v0 = b.new_value0(v_0.pos, OP_ARM64_CMN, types::type_flags)
                        v0.add_arg2(x, y)
                        b.reset_with_control(BLOCK_ARM64_NE, v0)
                        return true
                        (i0, z_0, z_1) = (i0 + 1, z_1, z_0)
                    }
                }
                break
            }
            while b.controls[0].op == OP_ARM64_CMP_WCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let z = v_0.args[0]
                if z.op != OP_ARM64_ADD {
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
                        let mutable v0 = b.new_value0(v_0.pos, OP_ARM64_CMNW, types::type_flags)
                        v0.add_arg2(x, y)
                        b.reset_with_control(BLOCK_ARM64_NE, v0)
                        return true
                        (i0, z_0, z_1) = (i0 + 1, z_1, z_0)
                    }
                }
                break
            }
            while b.controls[0].op == OP_ARM64_CMP {
                let v_0 = b.controls[0]
                _ = v_0.args[1]
                let x = v_0.args[0]
                let z = v_0.args[1]
                if z.op != OP_ARM64_NEG {
                    break
                }
                let y = z.args[0]
                if not (z.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARM64_CMN, types::type_flags)
                v0.add_arg2(x, y)
                b.reset_with_control(BLOCK_ARM64_NE, v0)
                return true
            }
            while b.controls[0].op == OP_ARM64_CMPW {
                let v_0 = b.controls[0]
                _ = v_0.args[1]
                let x = v_0.args[0]
                let z = v_0.args[1]
                if z.op != OP_ARM64_NEG {
                    break
                }
                let y = z.args[0]
                if not (z.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARM64_CMNW, types::type_flags)
                v0.add_arg2(x, y)
                b.reset_with_control(BLOCK_ARM64_NE, v0)
                return true
            }
            while b.controls[0].op == OP_ARM64_CM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int64(v_0.aux_int) != 0 {
                    break
                }
                let x = v_0.args[0]
                b.reset_with_control(BLOCK_ARM64_NZ, x)
                return true
            }
            while b.controls[0].op == OP_ARM64_CMP_WCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let x = v_0.args[0]
                b.reset_with_control(BLOCK_ARM64_NZW, x)
                return true
            }
            while b.controls[0].op == OP_ARM64_CM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int64(v_0.aux_int) != 0 {
                    break
                }
                let z = v_0.args[0]
                if z.op != OP_ARM64_MADD {
                    break
                }
                let y = z.args[2]
                let a = z.args[0]
                let x = z.args[1]
                if not (z.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARM64_CMN, types::type_flags)
                let mutable v1 = b.new_value0(v_0.pos, OP_ARM64_MUL, x.type)
                v1.add_arg2(x, y)
                v0.add_arg2(a, v1)
                b.reset_with_control(BLOCK_ARM64_NE, v0)
                return true
            }
            while b.controls[0].op == OP_ARM64_CM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int64(v_0.aux_int) != 0 {
                    break
                }
                let z = v_0.args[0]
                if z.op != OP_ARM64_MSUB {
                    break
                }
                let y = z.args[2]
                let a = z.args[0]
                let x = z.args[1]
                if not (z.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARM64_CMP, types::type_flags)
                let mutable v1 = b.new_value0(v_0.pos, OP_ARM64_MUL, x.type)
                v1.add_arg2(x, y)
                v0.add_arg2(a, v1)
                b.reset_with_control(BLOCK_ARM64_NE, v0)
                return true
            }
            while b.controls[0].op == OP_ARM64_CMP_WCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let z = v_0.args[0]
                if z.op != OP_ARM64_MADDW {
                    break
                }
                let y = z.args[2]
                let a = z.args[0]
                let x = z.args[1]
                if not (z.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARM64_CMNW, types::type_flags)
                let mutable v1 = b.new_value0(v_0.pos, OP_ARM64_MULW, x.type)
                v1.add_arg2(x, y)
                v0.add_arg2(a, v1)
                b.reset_with_control(BLOCK_ARM64_NE, v0)
                return true
            }
            while b.controls[0].op == OP_ARM64_CMP_WCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let z = v_0.args[0]
                if z.op != OP_ARM64_MSUBW {
                    break
                }
                let y = z.args[2]
                let a = z.args[0]
                let x = z.args[1]
                if not (z.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARM64_CMPW, types::type_flags)
                let mutable v1 = b.new_value0(v_0.pos, OP_ARM64_MULW, x.type)
                v1.add_arg2(x, y)
                v0.add_arg2(a, v1)
                b.reset_with_control(BLOCK_ARM64_NE, v0)
                return true
            }
            while b.controls[0].op == OP_ARM64_TS_TCONST {
                let v_0 = b.controls[0]
                let c = aux_int_to_int64(v_0.aux_int)
                let x = v_0.args[0]
                if not one_bit(c) {
                    break
                }
                b.reset_with_control(BLOCK_ARM64_TBNZ, x)
                b.aux_int = int64_to_aux_int(ntz64(c) as int64)
                return true
            }
            while b.controls[0].op == OP_ARM64_TST_WCONST {
                let v_0 = b.controls[0]
                let c = aux_int_to_int32(v_0.aux_int)
                let x = v_0.args[0]
                if not one_bit(c as uint32 as int64) {
                    break
                }
                b.reset_with_control(BLOCK_ARM64_TBNZ, x)
                b.aux_int = int64_to_aux_int(ntz64(c as uint32 as int64) as int64)
                return true
            }
            while b.controls[0].op == OP_ARM64_FLAG_CONSTANT {
                let v_0 = b.controls[0]
                let fc = aux_int_to_flag_constant(v_0.aux_int)
                if not fc.ne() {
                    break
                }
                b.reset(BLOCK_FIRST)
                return true
            }
            while b.controls[0].op == OP_ARM64_FLAG_CONSTANT {
                let v_0 = b.controls[0]
                let fc = aux_int_to_flag_constant(v_0.aux_int)
                if not (not fc.ne()) {
                    break
                }
                b.reset(BLOCK_FIRST)
                b.swap_successors()
                return true
            }
            while b.controls[0].op == OP_ARM64_INVERT_FLAGS {
                let v_0 = b.controls[0]
                let cmp = v_0.args[0]
                b.reset_with_control(BLOCK_ARM64_NE, cmp)
                return true
            }
        }
        BLOCK_ARM64_NZ => {
            while b.controls[0].op == OP_ARM64_EQUAL {
                let v_0 = b.controls[0]
                let cc = v_0.args[0]
                b.reset_with_control(BLOCK_ARM64_EQ, cc)
                return true
            }
            while b.controls[0].op == OP_ARM64_NOT_EQUAL {
                let v_0 = b.controls[0]
                let cc = v_0.args[0]
                b.reset_with_control(BLOCK_ARM64_NE, cc)
                return true
            }
            while b.controls[0].op == OP_ARM64_LESS_THAN {
                let v_0 = b.controls[0]
                let cc = v_0.args[0]
                b.reset_with_control(BLOCK_ARM64_LT, cc)
                return true
            }
            while b.controls[0].op == OP_ARM64_LESS_THAN_U {
                let v_0 = b.controls[0]
                let cc = v_0.args[0]
                b.reset_with_control(BLOCK_ARM64_ULT, cc)
                return true
            }
            while b.controls[0].op == OP_ARM64_LESS_EQUAL {
                let v_0 = b.controls[0]
                let cc = v_0.args[0]
                b.reset_with_control(BLOCK_ARM64_LE, cc)
                return true
            }
            while b.controls[0].op == OP_ARM64_LESS_EQUAL_U {
                let v_0 = b.controls[0]
                let cc = v_0.args[0]
                b.reset_with_control(BLOCK_ARM64_ULE, cc)
                return true
            }
            while b.controls[0].op == OP_ARM64_GREATER_THAN {
                let v_0 = b.controls[0]
                let cc = v_0.args[0]
                b.reset_with_control(BLOCK_ARM64_GT, cc)
                return true
            }
            while b.controls[0].op == OP_ARM64_GREATER_THAN_U {
                let v_0 = b.controls[0]
                let cc = v_0.args[0]
                b.reset_with_control(BLOCK_ARM64_UGT, cc)
                return true
            }
            while b.controls[0].op == OP_ARM64_GREATER_EQUAL {
                let v_0 = b.controls[0]
                let cc = v_0.args[0]
                b.reset_with_control(BLOCK_ARM64_GE, cc)
                return true
            }
            while b.controls[0].op == OP_ARM64_GREATER_EQUAL_U {
                let v_0 = b.controls[0]
                let cc = v_0.args[0]
                b.reset_with_control(BLOCK_ARM64_UGE, cc)
                return true
            }
            while b.controls[0].op == OP_ARM64_LESS_THAN_F {
                let v_0 = b.controls[0]
                let cc = v_0.args[0]
                b.reset_with_control(BLOCK_ARM64_FLT, cc)
                return true
            }
            while b.controls[0].op == OP_ARM64_LESS_EQUAL_F {
                let v_0 = b.controls[0]
                let cc = v_0.args[0]
                b.reset_with_control(BLOCK_ARM64_FLE, cc)
                return true
            }
            while b.controls[0].op == OP_ARM64_GREATER_THAN_F {
                let v_0 = b.controls[0]
                let cc = v_0.args[0]
                b.reset_with_control(BLOCK_ARM64_FGT, cc)
                return true
            }
            while b.controls[0].op == OP_ARM64_GREATER_EQUAL_F {
                let v_0 = b.controls[0]
                let cc = v_0.args[0]
                b.reset_with_control(BLOCK_ARM64_FGE, cc)
                return true
            }
            while b.controls[0].op == OP_ARM64_SUB {
                let sub = b.controls[0]
                let y = sub.args[1]
                let x = sub.args[0]
                if not (sub.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(sub.pos, OP_ARM64_CMP, types::type_flags)
                v0.add_arg2(x, y)
                b.reset_with_control(BLOCK_ARM64_NE, v0)
                return true
            }
            while b.controls[0].op == OP_ARM64_SU_BCONST {
                let sub = b.controls[0]
                let c = aux_int_to_int64(sub.aux_int)
                let y = sub.args[0]
                if not (sub.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(sub.pos, OP_ARM64_CM_PCONST, types::type_flags)
                v0.aux_int = int64_to_aux_int(c)
                v0.add_arg(y)
                b.reset_with_control(BLOCK_ARM64_NE, v0)
                return true
            }
            while b.controls[0].op == OP_ARM64_AN_DCONST {
                let v_0 = b.controls[0]
                let c = aux_int_to_int64(v_0.aux_int)
                let x = v_0.args[0]
                if not one_bit(c) {
                    break
                }
                b.reset_with_control(BLOCK_ARM64_TBNZ, x)
                b.aux_int = int64_to_aux_int(ntz64(c) as int64)
                return true
            }
            while b.controls[0].op == OP_ARM64_SR_LCONST {
                let s = b.controls[0]
                if aux_int_to_int64(s.aux_int) != 63 {
                    break
                }
                let x = s.args[0]
                if not (s.uses == 1) {
                    break
                }
                b.reset_with_control(BLOCK_ARM64_TBNZ, x)
                b.aux_int = int64_to_aux_int(63)
                return true
            }
            while b.controls[0].op == OP_ARM64_SR_ACONST {
                let s = b.controls[0]
                if aux_int_to_int64(s.aux_int) != 63 {
                    break
                }
                let x = s.args[0]
                if not (s.uses == 1) {
                    break
                }
                b.reset_with_control(BLOCK_ARM64_TBNZ, x)
                b.aux_int = int64_to_aux_int(63)
                return true
            }
            while b.controls[0].op == OP_ARM64_MOV_DCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int64(v_0.aux_int) != 0 {
                    break
                }
                b.reset(BLOCK_FIRST)
                b.swap_successors()
                return true
            }
            while b.controls[0].op == OP_ARM64_MOV_DCONST {
                let v_0 = b.controls[0]
                let c = aux_int_to_int64(v_0.aux_int)
                if not (c != 0) {
                    break
                }
                b.reset(BLOCK_FIRST)
                return true
            }
        }
        BLOCK_ARM64_NZW => {
            while b.controls[0].op == OP_ARM64_SUB {
                let sub = b.controls[0]
                let y = sub.args[1]
                let x = sub.args[0]
                if not (sub.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(sub.pos, OP_ARM64_CMPW, types::type_flags)
                v0.add_arg2(x, y)
                b.reset_with_control(BLOCK_ARM64_NE, v0)
                return true
            }
            while b.controls[0].op == OP_ARM64_SU_BCONST {
                let sub = b.controls[0]
                let c = aux_int_to_int64(sub.aux_int)
                let y = sub.args[0]
                if not (sub.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(sub.pos, OP_ARM64_CMP_WCONST, types::type_flags)
                v0.aux_int = int32_to_aux_int(c as int32)
                v0.add_arg(y)
                b.reset_with_control(BLOCK_ARM64_NE, v0)
                return true
            }
            while b.controls[0].op == OP_ARM64_AN_DCONST {
                let v_0 = b.controls[0]
                let c = aux_int_to_int64(v_0.aux_int)
                let x = v_0.args[0]
                if not one_bit(c as uint32 as int64) {
                    break
                }
                b.reset_with_control(BLOCK_ARM64_TBNZ, x)
                b.aux_int = int64_to_aux_int(ntz64(c as uint32 as int64) as int64)
                return true
            }
            while b.controls[0].op == OP_ARM64_MOV_DCONST {
                let v_0 = b.controls[0]
                let c = aux_int_to_int64(v_0.aux_int)
                if not (c as int32 == 0) {
                    break
                }
                b.reset(BLOCK_FIRST)
                b.swap_successors()
                return true
            }
            while b.controls[0].op == OP_ARM64_MOV_DCONST {
                let v_0 = b.controls[0]
                let c = aux_int_to_int64(v_0.aux_int)
                if not (c as int32 != 0) {
                    break
                }
                b.reset(BLOCK_FIRST)
                return true
            }
        }
        BLOCK_ARM64_TBNZ => {
            while b.controls[0].op == OP_ARM64_EQUAL {
                let v_0 = b.controls[0]
                let cc = v_0.args[0]
                if aux_int_to_int64(b.aux_int) != 0 {
                    break
                }
                b.reset_with_control(BLOCK_ARM64_EQ, cc)
                return true
            }
            while b.controls[0].op == OP_ARM64_NOT_EQUAL {
                let v_0 = b.controls[0]
                let cc = v_0.args[0]
                if aux_int_to_int64(b.aux_int) != 0 {
                    break
                }
                b.reset_with_control(BLOCK_ARM64_NE, cc)
                return true
            }
            while b.controls[0].op == OP_ARM64_LESS_THAN {
                let v_0 = b.controls[0]
                let cc = v_0.args[0]
                if aux_int_to_int64(b.aux_int) != 0 {
                    break
                }
                b.reset_with_control(BLOCK_ARM64_LT, cc)
                return true
            }
            while b.controls[0].op == OP_ARM64_LESS_THAN_U {
                let v_0 = b.controls[0]
                let cc = v_0.args[0]
                if aux_int_to_int64(b.aux_int) != 0 {
                    break
                }
                b.reset_with_control(BLOCK_ARM64_ULT, cc)
                return true
            }
            while b.controls[0].op == OP_ARM64_LESS_EQUAL {
                let v_0 = b.controls[0]
                let cc = v_0.args[0]
                if aux_int_to_int64(b.aux_int) != 0 {
                    break
                }
                b.reset_with_control(BLOCK_ARM64_LE, cc)
                return true
            }
            while b.controls[0].op == OP_ARM64_LESS_EQUAL_U {
                let v_0 = b.controls[0]
                let cc = v_0.args[0]
                if aux_int_to_int64(b.aux_int) != 0 {
                    break
                }
                b.reset_with_control(BLOCK_ARM64_ULE, cc)
                return true
            }
            while b.controls[0].op == OP_ARM64_GREATER_THAN {
                let v_0 = b.controls[0]
                let cc = v_0.args[0]
                if aux_int_to_int64(b.aux_int) != 0 {
                    break
                }
                b.reset_with_control(BLOCK_ARM64_GT, cc)
                return true
            }
            while b.controls[0].op == OP_ARM64_GREATER_THAN_U {
                let v_0 = b.controls[0]
                let cc = v_0.args[0]
                if aux_int_to_int64(b.aux_int) != 0 {
                    break
                }
                b.reset_with_control(BLOCK_ARM64_UGT, cc)
                return true
            }
            while b.controls[0].op == OP_ARM64_GREATER_EQUAL {
                let v_0 = b.controls[0]
                let cc = v_0.args[0]
                if aux_int_to_int64(b.aux_int) != 0 {
                    break
                }
                b.reset_with_control(BLOCK_ARM64_GE, cc)
                return true
            }
            while b.controls[0].op == OP_ARM64_GREATER_EQUAL_U {
                let v_0 = b.controls[0]
                let cc = v_0.args[0]
                if aux_int_to_int64(b.aux_int) != 0 {
                    break
                }
                b.reset_with_control(BLOCK_ARM64_UGE, cc)
                return true
            }
            while b.controls[0].op == OP_ARM64_LESS_THAN_F {
                let v_0 = b.controls[0]
                let cc = v_0.args[0]
                if aux_int_to_int64(b.aux_int) != 0 {
                    break
                }
                b.reset_with_control(BLOCK_ARM64_FLT, cc)
                return true
            }
            while b.controls[0].op == OP_ARM64_LESS_EQUAL_F {
                let v_0 = b.controls[0]
                let cc = v_0.args[0]
                if aux_int_to_int64(b.aux_int) != 0 {
                    break
                }
                b.reset_with_control(BLOCK_ARM64_FLE, cc)
                return true
            }
            while b.controls[0].op == OP_ARM64_GREATER_THAN_F {
                let v_0 = b.controls[0]
                let cc = v_0.args[0]
                if aux_int_to_int64(b.aux_int) != 0 {
                    break
                }
                b.reset_with_control(BLOCK_ARM64_FGT, cc)
                return true
            }
            while b.controls[0].op == OP_ARM64_GREATER_EQUAL_F {
                let v_0 = b.controls[0]
                let cc = v_0.args[0]
                if aux_int_to_int64(b.aux_int) != 0 {
                    break
                }
                b.reset_with_control(BLOCK_ARM64_FGE, cc)
                return true
            }
            while b.controls[0].op == OP_ARM64_XO_RCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int64(v_0.aux_int) != 1 {
                    break
                }
                let x = v_0.args[0]
                if aux_int_to_int64(b.aux_int) != 0 {
                    break
                }
                b.reset_with_control(BLOCK_ARM64_TBZ, x)
                b.aux_int = int64_to_aux_int(0)
                return true
            }
            while b.controls[0].op == OP_ARM64_SR_LCONST {
                let sv = b.controls[0]
                let s = aux_int_to_int64(sv.aux_int)
                let x = sv.args[0]
                let t = aux_int_to_int64(b.aux_int)
                if not (t + s < 64 and sv.uses == 1) {
                    break
                }
                b.reset_with_control(BLOCK_ARM64_TBNZ, x)
                b.aux_int = int64_to_aux_int(t + s)
                return true
            }
            while b.controls[0].op == OP_ARM64_SR_LCONST {
                let v_0 = b.controls[0]
                let s = aux_int_to_int64(v_0.aux_int)
                let t = aux_int_to_int64(b.aux_int)
                if not (t + s >= 64) {
                    break
                }
                b.reset(BLOCK_FIRST)
                b.swap_successors()
                return true
            }
            while b.controls[0].op == OP_ARM64_SL_LCONST {
                let sv = b.controls[0]
                let s = aux_int_to_int64(sv.aux_int)
                let x = sv.args[0]
                let t = aux_int_to_int64(b.aux_int)
                if not (t - s >= 0 and sv.uses == 1) {
                    break
                }
                b.reset_with_control(BLOCK_ARM64_TBNZ, x)
                b.aux_int = int64_to_aux_int(t - s)
                return true
            }
            while b.controls[0].op == OP_ARM64_SL_LCONST {
                let v_0 = b.controls[0]
                let s = aux_int_to_int64(v_0.aux_int)
                let t = aux_int_to_int64(b.aux_int)
                if not (t - s < 0) {
                    break
                }
                b.reset(BLOCK_FIRST)
                b.swap_successors()
                return true
            }
            while b.controls[0].op == OP_ARM64_RO_RCONST {
                let rv = b.controls[0]
                let r = aux_int_to_int64(rv.aux_int)
                let x = rv.args[0]
                let t = aux_int_to_int64(b.aux_int)
                if not (rv.uses == 1) {
                    break
                }
                b.reset_with_control(BLOCK_ARM64_TBNZ, x)
                b.aux_int = int64_to_aux_int((((t + r) as uint64) % 64) as int64)
                return true
            }
            while b.controls[0].op == OP_ARM64_SR_ACONST {
                let sv = b.controls[0]
                let s = aux_int_to_int64(sv.aux_int)
                let x = sv.args[0]
                let t = aux_int_to_int64(b.aux_int)
                if not (t + s < 64 and sv.uses == 1) {
                    break
                }
                b.reset_with_control(BLOCK_ARM64_TBNZ, x)
                b.aux_int = int64_to_aux_int(t + s)
                return true
            }
            while b.controls[0].op == OP_ARM64_SR_ACONST {
                let sv = b.controls[0]
                let s = aux_int_to_int64(sv.aux_int)
                let x = sv.args[0]
                let t = aux_int_to_int64(b.aux_int)
                if not (t + s >= 64 and sv.uses == 1) {
                    break
                }
                b.reset_with_control(BLOCK_ARM64_TBNZ, x)
                b.aux_int = int64_to_aux_int(63)
                return true
            }
        }
        BLOCK_ARM64_TBZ => {
            while b.controls[0].op == OP_ARM64_XO_RCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int64(v_0.aux_int) != 1 {
                    break
                }
                let x = v_0.args[0]
                if aux_int_to_int64(b.aux_int) != 0 {
                    break
                }
                b.reset_with_control(BLOCK_ARM64_TBNZ, x)
                b.aux_int = int64_to_aux_int(0)
                return true
            }
            while b.controls[0].op == OP_ARM64_SR_LCONST {
                let sv = b.controls[0]
                let s = aux_int_to_int64(sv.aux_int)
                let x = sv.args[0]
                let t = aux_int_to_int64(b.aux_int)
                if not (t + s < 64 and sv.uses == 1) {
                    break
                }
                b.reset_with_control(BLOCK_ARM64_TBZ, x)
                b.aux_int = int64_to_aux_int(t + s)
                return true
            }
            while b.controls[0].op == OP_ARM64_SR_LCONST {
                let v_0 = b.controls[0]
                let s = aux_int_to_int64(v_0.aux_int)
                let t = aux_int_to_int64(b.aux_int)
                if not (t + s >= 64) {
                    break
                }
                b.reset(BLOCK_FIRST)
                return true
            }
            while b.controls[0].op == OP_ARM64_SL_LCONST {
                let sv = b.controls[0]
                let s = aux_int_to_int64(sv.aux_int)
                let x = sv.args[0]
                let t = aux_int_to_int64(b.aux_int)
                if not (t - s >= 0 and sv.uses == 1) {
                    break
                }
                b.reset_with_control(BLOCK_ARM64_TBZ, x)
                b.aux_int = int64_to_aux_int(t - s)
                return true
            }
            while b.controls[0].op == OP_ARM64_SL_LCONST {
                let v_0 = b.controls[0]
                let s = aux_int_to_int64(v_0.aux_int)
                let t = aux_int_to_int64(b.aux_int)
                if not (t - s < 0) {
                    break
                }
                b.reset(BLOCK_FIRST)
                return true
            }
            while b.controls[0].op == OP_ARM64_RO_RCONST {
                let rv = b.controls[0]
                let r = aux_int_to_int64(rv.aux_int)
                let x = rv.args[0]
                let t = aux_int_to_int64(b.aux_int)
                if not (rv.uses == 1) {
                    break
                }
                b.reset_with_control(BLOCK_ARM64_TBZ, x)
                b.aux_int = int64_to_aux_int((((t + r) as uint64) % 64) as int64)
                return true
            }
            while b.controls[0].op == OP_ARM64_SR_ACONST {
                let sv = b.controls[0]
                let s = aux_int_to_int64(sv.aux_int)
                let x = sv.args[0]
                let t = aux_int_to_int64(b.aux_int)
                if not (t + s < 64 and sv.uses == 1) {
                    break
                }
                b.reset_with_control(BLOCK_ARM64_TBZ, x)
                b.aux_int = int64_to_aux_int(t + s)
                return true
            }
            while b.controls[0].op == OP_ARM64_SR_ACONST {
                let sv = b.controls[0]
                let s = aux_int_to_int64(sv.aux_int)
                let x = sv.args[0]
                let t = aux_int_to_int64(b.aux_int)
                if not (t + s >= 64 and sv.uses == 1) {
                    break
                }
                b.reset_with_control(BLOCK_ARM64_TBZ, x)
                b.aux_int = int64_to_aux_int(63)
                return true
            }
        }
        BLOCK_ARM64_UGE => {
            while b.controls[0].op == OP_ARM64_FLAG_CONSTANT {
                let v_0 = b.controls[0]
                let fc = aux_int_to_flag_constant(v_0.aux_int)
                if not fc.uge() {
                    break
                }
                b.reset(BLOCK_FIRST)
                return true
            }
            while b.controls[0].op == OP_ARM64_FLAG_CONSTANT {
                let v_0 = b.controls[0]
                let fc = aux_int_to_flag_constant(v_0.aux_int)
                if not (not fc.uge()) {
                    break
                }
                b.reset(BLOCK_FIRST)
                b.swap_successors()
                return true
            }
            while b.controls[0].op == OP_ARM64_INVERT_FLAGS {
                let v_0 = b.controls[0]
                let cmp = v_0.args[0]
                b.reset_with_control(BLOCK_ARM64_ULE, cmp)
                return true
            }
        }
        BLOCK_ARM64_UGT => {
            while b.controls[0].op == OP_ARM64_CM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int64(v_0.aux_int) != 0 {
                    break
                }
                let x = v_0.args[0]
                let mutable v0 = b.new_value0(v_0.pos, OP_ARM64_CM_PCONST, types::type_flags)
                v0.aux_int = int64_to_aux_int(0)
                v0.add_arg(x)
                b.reset_with_control(BLOCK_ARM64_NE, v0)
                return true
            }
            while b.controls[0].op == OP_ARM64_CMP_WCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let x = v_0.args[0]
                let mutable v0 = b.new_value0(v_0.pos, OP_ARM64_CMP_WCONST, types::type_flags)
                v0.aux_int = int32_to_aux_int(0)
                v0.add_arg(x)
                b.reset_with_control(BLOCK_ARM64_NE, v0)
                return true
            }
            while b.controls[0].op == OP_ARM64_FLAG_CONSTANT {
                let v_0 = b.controls[0]
                let fc = aux_int_to_flag_constant(v_0.aux_int)
                if not fc.ugt() {
                    break
                }
                b.reset(BLOCK_FIRST)
                return true
            }
            while b.controls[0].op == OP_ARM64_FLAG_CONSTANT {
                let v_0 = b.controls[0]
                let fc = aux_int_to_flag_constant(v_0.aux_int)
                if not (not fc.ugt()) {
                    break
                }
                b.reset(BLOCK_FIRST)
                b.swap_successors()
                return true
            }
            while b.controls[0].op == OP_ARM64_INVERT_FLAGS {
                let v_0 = b.controls[0]
                let cmp = v_0.args[0]
                b.reset_with_control(BLOCK_ARM64_ULT, cmp)
                return true
            }
        }
        BLOCK_ARM64_ULE => {
            while b.controls[0].op == OP_ARM64_CM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int64(v_0.aux_int) != 0 {
                    break
                }
                let x = v_0.args[0]
                let mutable v0 = b.new_value0(v_0.pos, OP_ARM64_CM_PCONST, types::type_flags)
                v0.aux_int = int64_to_aux_int(0)
                v0.add_arg(x)
                b.reset_with_control(BLOCK_ARM64_EQ, v0)
                return true
            }
            while b.controls[0].op == OP_ARM64_CMP_WCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let x = v_0.args[0]
                let mutable v0 = b.new_value0(v_0.pos, OP_ARM64_CMP_WCONST, types::type_flags)
                v0.aux_int = int32_to_aux_int(0)
                v0.add_arg(x)
                b.reset_with_control(BLOCK_ARM64_EQ, v0)
                return true
            }
            while b.controls[0].op == OP_ARM64_FLAG_CONSTANT {
                let v_0 = b.controls[0]
                let fc = aux_int_to_flag_constant(v_0.aux_int)
                if not fc.ule() {
                    break
                }
                b.reset(BLOCK_FIRST)
                return true
            }
            while b.controls[0].op == OP_ARM64_FLAG_CONSTANT {
                let v_0 = b.controls[0]
                let fc = aux_int_to_flag_constant(v_0.aux_int)
                if not (not fc.ule()) {
                    break
                }
                b.reset(BLOCK_FIRST)
                b.swap_successors()
                return true
            }
            while b.controls[0].op == OP_ARM64_INVERT_FLAGS {
                let v_0 = b.controls[0]
                let cmp = v_0.args[0]
                b.reset_with_control(BLOCK_ARM64_UGE, cmp)
                return true
            }
        }
        BLOCK_ARM64_ULT => {
            while b.controls[0].op == OP_ARM64_FLAG_CONSTANT {
                let v_0 = b.controls[0]
                let fc = aux_int_to_flag_constant(v_0.aux_int)
                if not fc.ult() {
                    break
                }
                b.reset(BLOCK_FIRST)
                return true
            }
            while b.controls[0].op == OP_ARM64_FLAG_CONSTANT {
                let v_0 = b.controls[0]
                let fc = aux_int_to_flag_constant(v_0.aux_int)
                if not (not fc.ult()) {
                    break
                }
                b.reset(BLOCK_FIRST)
                b.swap_successors()
                return true
            }
            while b.controls[0].op == OP_ARM64_INVERT_FLAGS {
                let v_0 = b.controls[0]
                let cmp = v_0.args[0]
                b.reset_with_control(BLOCK_ARM64_UGT, cmp)
                return true
            }
        }
        BLOCK_ARM64_Z => {
            while b.controls[0].op == OP_ARM64_SUB {
                let sub = b.controls[0]
                let y = sub.args[1]
                let x = sub.args[0]
                if not (sub.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(sub.pos, OP_ARM64_CMP, types::type_flags)
                v0.add_arg2(x, y)
                b.reset_with_control(BLOCK_ARM64_EQ, v0)
                return true
            }
            while b.controls[0].op == OP_ARM64_SU_BCONST {
                let sub = b.controls[0]
                let c = aux_int_to_int64(sub.aux_int)
                let y = sub.args[0]
                if not (sub.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(sub.pos, OP_ARM64_CM_PCONST, types::type_flags)
                v0.aux_int = int64_to_aux_int(c)
                v0.add_arg(y)
                b.reset_with_control(BLOCK_ARM64_EQ, v0)
                return true
            }
            while b.controls[0].op == OP_ARM64_AN_DCONST {
                let v_0 = b.controls[0]
                let c = aux_int_to_int64(v_0.aux_int)
                let x = v_0.args[0]
                if not one_bit(c) {
                    break
                }
                b.reset_with_control(BLOCK_ARM64_TBZ, x)
                b.aux_int = int64_to_aux_int(ntz64(c) as int64)
                return true
            }
            while b.controls[0].op == OP_ARM64_SR_LCONST {
                let s = b.controls[0]
                if aux_int_to_int64(s.aux_int) != 63 {
                    break
                }
                let x = s.args[0]
                if not (s.uses == 1) {
                    break
                }
                b.reset_with_control(BLOCK_ARM64_TBZ, x)
                b.aux_int = int64_to_aux_int(63)
                return true
            }
            while b.controls[0].op == OP_ARM64_SR_ACONST {
                let s = b.controls[0]
                if aux_int_to_int64(s.aux_int) != 63 {
                    break
                }
                let x = s.args[0]
                if not (s.uses == 1) {
                    break
                }
                b.reset_with_control(BLOCK_ARM64_TBZ, x)
                b.aux_int = int64_to_aux_int(63)
                return true
            }
            while b.controls[0].op == OP_ARM64_MOV_DCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int64(v_0.aux_int) != 0 {
                    break
                }
                b.reset(BLOCK_FIRST)
                return true
            }
            while b.controls[0].op == OP_ARM64_MOV_DCONST {
                let v_0 = b.controls[0]
                let c = aux_int_to_int64(v_0.aux_int)
                if not (c != 0) {
                    break
                }
                b.reset(BLOCK_FIRST)
                b.swap_successors()
                return true
            }
        }
        BLOCK_ARM64_ZW => {
            while b.controls[0].op == OP_ARM64_SUB {
                let sub = b.controls[0]
                let y = sub.args[1]
                let x = sub.args[0]
                if not (sub.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(sub.pos, OP_ARM64_CMPW, types::type_flags)
                v0.add_arg2(x, y)
                b.reset_with_control(BLOCK_ARM64_EQ, v0)
                return true
            }
            while b.controls[0].op == OP_ARM64_SU_BCONST {
                let sub = b.controls[0]
                let c = aux_int_to_int64(sub.aux_int)
                let y = sub.args[0]
                if not (sub.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(sub.pos, OP_ARM64_CMP_WCONST, types::type_flags)
                v0.aux_int = int32_to_aux_int(c as int32)
                v0.add_arg(y)
                b.reset_with_control(BLOCK_ARM64_EQ, v0)
                return true
            }
            while b.controls[0].op == OP_ARM64_AN_DCONST {
                let v_0 = b.controls[0]
                let c = aux_int_to_int64(v_0.aux_int)
                let x = v_0.args[0]
                if not one_bit(c as uint32 as int64) {
                    break
                }
                b.reset_with_control(BLOCK_ARM64_TBZ, x)
                b.aux_int = int64_to_aux_int(ntz64(c as uint32 as int64) as int64)
                return true
            }
            while b.controls[0].op == OP_ARM64_MOV_DCONST {
                let v_0 = b.controls[0]
                let c = aux_int_to_int64(v_0.aux_int)
                if not (c as int32 == 0) {
                    break
                }
                b.reset(BLOCK_FIRST)
                return true
            }
            while b.controls[0].op == OP_ARM64_MOV_DCONST {
                let v_0 = b.controls[0]
                let c = aux_int_to_int64(v_0.aux_int)
                if not (c as int32 != 0) {
                    break
                }
                b.reset(BLOCK_FIRST)
                b.swap_successors()
                return true
            }
        }
    }
    return false
}
