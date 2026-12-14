// Code generated from _gen/ARM.rules using 'go generate'; DO NOT EDIT.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/rewriteARM.go
module ssa

import internal.buildcfg
import cmd.compile.internal.types
import unsafe as _

//go:linkname rewrite_value_arm cmd/compile/internal/ssa.rewriteValueARM
function rewrite_value_arm(mutable v: &Value) -> boolean {
    when v.op is {
        OP_ARMADC => {
            return rewrite_value_arm_op_armadc(v)
        }
        OP_ARMAD_CCONST => {
            return rewrite_value_arm_op_armad_cconst(v)
        }
        OP_ARMAD_CSHIFT_LL => {
            return rewrite_value_arm_op_armad_cshift_ll(v)
        }
        OP_ARMAD_CSHIFT_L_LREG => {
            return rewrite_value_arm_op_armad_cshift_l_lreg(v)
        }
        OP_ARMAD_CSHIFT_RA => {
            return rewrite_value_arm_op_armad_cshift_ra(v)
        }
        OP_ARMAD_CSHIFT_R_AREG => {
            return rewrite_value_arm_op_armad_cshift_r_areg(v)
        }
        OP_ARMAD_CSHIFT_RL => {
            return rewrite_value_arm_op_armad_cshift_rl(v)
        }
        OP_ARMAD_CSHIFT_R_LREG => {
            return rewrite_value_arm_op_armad_cshift_r_lreg(v)
        }
        OP_ARMADD => {
            return rewrite_value_arm_op_armadd(v)
        }
        OP_ARMADDD => {
            return rewrite_value_arm_op_armaddd(v)
        }
        OP_ARMADDF => {
            return rewrite_value_arm_op_armaddf(v)
        }
        OP_ARMADDS => {
            return rewrite_value_arm_op_armadds(v)
        }
        OP_ARMADD_SSHIFT_LL => {
            return rewrite_value_arm_op_armadd_sshift_ll(v)
        }
        OP_ARMADD_SSHIFT_L_LREG => {
            return rewrite_value_arm_op_armadd_sshift_l_lreg(v)
        }
        OP_ARMADD_SSHIFT_RA => {
            return rewrite_value_arm_op_armadd_sshift_ra(v)
        }
        OP_ARMADD_SSHIFT_R_AREG => {
            return rewrite_value_arm_op_armadd_sshift_r_areg(v)
        }
        OP_ARMADD_SSHIFT_RL => {
            return rewrite_value_arm_op_armadd_sshift_rl(v)
        }
        OP_ARMADD_SSHIFT_R_LREG => {
            return rewrite_value_arm_op_armadd_sshift_r_lreg(v)
        }
        OP_ARMAD_DCONST => {
            return rewrite_value_arm_op_armad_dconst(v)
        }
        OP_ARMAD_DSHIFT_LL => {
            return rewrite_value_arm_op_armad_dshift_ll(v)
        }
        OP_ARMAD_DSHIFT_L_LREG => {
            return rewrite_value_arm_op_armad_dshift_l_lreg(v)
        }
        OP_ARMAD_DSHIFT_RA => {
            return rewrite_value_arm_op_armad_dshift_ra(v)
        }
        OP_ARMAD_DSHIFT_R_AREG => {
            return rewrite_value_arm_op_armad_dshift_r_areg(v)
        }
        OP_ARMAD_DSHIFT_RL => {
            return rewrite_value_arm_op_armad_dshift_rl(v)
        }
        OP_ARMAD_DSHIFT_R_LREG => {
            return rewrite_value_arm_op_armad_dshift_r_lreg(v)
        }
        OP_ARMAND => {
            return rewrite_value_arm_op_armand(v)
        }
        OP_ARMAN_DCONST => {
            return rewrite_value_arm_op_arman_dconst(v)
        }
        OP_ARMAN_DSHIFT_LL => {
            return rewrite_value_arm_op_arman_dshift_ll(v)
        }
        OP_ARMAN_DSHIFT_L_LREG => {
            return rewrite_value_arm_op_arman_dshift_l_lreg(v)
        }
        OP_ARMAN_DSHIFT_RA => {
            return rewrite_value_arm_op_arman_dshift_ra(v)
        }
        OP_ARMAN_DSHIFT_R_AREG => {
            return rewrite_value_arm_op_arman_dshift_r_areg(v)
        }
        OP_ARMAN_DSHIFT_RL => {
            return rewrite_value_arm_op_arman_dshift_rl(v)
        }
        OP_ARMAN_DSHIFT_R_LREG => {
            return rewrite_value_arm_op_arman_dshift_r_lreg(v)
        }
        OP_ARMBFX => {
            return rewrite_value_arm_op_armbfx(v)
        }
        OP_ARMBFXU => {
            return rewrite_value_arm_op_armbfxu(v)
        }
        OP_ARMBIC => {
            return rewrite_value_arm_op_armbic(v)
        }
        OP_ARMBI_CCONST => {
            return rewrite_value_arm_op_armbi_cconst(v)
        }
        OP_ARMBI_CSHIFT_LL => {
            return rewrite_value_arm_op_armbi_cshift_ll(v)
        }
        OP_ARMBI_CSHIFT_L_LREG => {
            return rewrite_value_arm_op_armbi_cshift_l_lreg(v)
        }
        OP_ARMBI_CSHIFT_RA => {
            return rewrite_value_arm_op_armbi_cshift_ra(v)
        }
        OP_ARMBI_CSHIFT_R_AREG => {
            return rewrite_value_arm_op_armbi_cshift_r_areg(v)
        }
        OP_ARMBI_CSHIFT_RL => {
            return rewrite_value_arm_op_armbi_cshift_rl(v)
        }
        OP_ARMBI_CSHIFT_R_LREG => {
            return rewrite_value_arm_op_armbi_cshift_r_lreg(v)
        }
        OP_ARMCMN => {
            return rewrite_value_arm_op_armcmn(v)
        }
        OP_ARMCM_NCONST => {
            return rewrite_value_arm_op_armcm_nconst(v)
        }
        OP_ARMCM_NSHIFT_LL => {
            return rewrite_value_arm_op_armcm_nshift_ll(v)
        }
        OP_ARMCM_NSHIFT_L_LREG => {
            return rewrite_value_arm_op_armcm_nshift_l_lreg(v)
        }
        OP_ARMCM_NSHIFT_RA => {
            return rewrite_value_arm_op_armcm_nshift_ra(v)
        }
        OP_ARMCM_NSHIFT_R_AREG => {
            return rewrite_value_arm_op_armcm_nshift_r_areg(v)
        }
        OP_ARMCM_NSHIFT_RL => {
            return rewrite_value_arm_op_armcm_nshift_rl(v)
        }
        OP_ARMCM_NSHIFT_R_LREG => {
            return rewrite_value_arm_op_armcm_nshift_r_lreg(v)
        }
        OP_ARMCMOVWH_SCONST => {
            return rewrite_value_arm_op_armcmovwh_sconst(v)
        }
        OP_ARMCMOVWL_SCONST => {
            return rewrite_value_arm_op_armcmovwl_sconst(v)
        }
        OP_ARMCMP => {
            return rewrite_value_arm_op_armcmp(v)
        }
        OP_ARMCMPD => {
            return rewrite_value_arm_op_armcmpd(v)
        }
        OP_ARMCMPF => {
            return rewrite_value_arm_op_armcmpf(v)
        }
        OP_ARMCM_PCONST => {
            return rewrite_value_arm_op_armcm_pconst(v)
        }
        OP_ARMCM_PSHIFT_LL => {
            return rewrite_value_arm_op_armcm_pshift_ll(v)
        }
        OP_ARMCM_PSHIFT_L_LREG => {
            return rewrite_value_arm_op_armcm_pshift_l_lreg(v)
        }
        OP_ARMCM_PSHIFT_RA => {
            return rewrite_value_arm_op_armcm_pshift_ra(v)
        }
        OP_ARMCM_PSHIFT_R_AREG => {
            return rewrite_value_arm_op_armcm_pshift_r_areg(v)
        }
        OP_ARMCM_PSHIFT_RL => {
            return rewrite_value_arm_op_armcm_pshift_rl(v)
        }
        OP_ARMCM_PSHIFT_R_LREG => {
            return rewrite_value_arm_op_armcm_pshift_r_lreg(v)
        }
        OP_ARM_EQUAL => {
            return rewrite_value_arm_op_arm_equal(v)
        }
        OP_ARM_GREATER_EQUAL => {
            return rewrite_value_arm_op_arm_greater_equal(v)
        }
        OP_ARM_GREATER_EQUAL_U => {
            return rewrite_value_arm_op_arm_greater_equal_u(v)
        }
        OP_ARM_GREATER_THAN => {
            return rewrite_value_arm_op_arm_greater_than(v)
        }
        OP_ARM_GREATER_THAN_U => {
            return rewrite_value_arm_op_arm_greater_than_u(v)
        }
        OP_ARM_LESS_EQUAL => {
            return rewrite_value_arm_op_arm_less_equal(v)
        }
        OP_ARM_LESS_EQUAL_U => {
            return rewrite_value_arm_op_arm_less_equal_u(v)
        }
        OP_ARM_LESS_THAN => {
            return rewrite_value_arm_op_arm_less_than(v)
        }
        OP_ARM_LESS_THAN_U => {
            return rewrite_value_arm_op_arm_less_than_u(v)
        }
        OP_ARM_LOWERED_PANIC_BOUNDS_RC => {
            return rewrite_value_arm_op_arm_lowered_panic_bounds_rc(v)
        }
        OP_ARM_LOWERED_PANIC_BOUNDS_RR => {
            return rewrite_value_arm_op_arm_lowered_panic_bounds_rr(v)
        }
        OP_ARM_LOWERED_PANIC_EXTEND_RC => {
            return rewrite_value_arm_op_arm_lowered_panic_extend_rc(v)
        }
        OP_ARM_LOWERED_PANIC_EXTEND_RR => {
            return rewrite_value_arm_op_arm_lowered_panic_extend_rr(v)
        }
        OP_ARMMOVB_ULOAD => {
            return rewrite_value_arm_op_armmovb_uload(v)
        }
        OP_ARMMOVB_ULOADIDX => {
            return rewrite_value_arm_op_armmovb_uloadidx(v)
        }
        OP_ARMMOVB_UREG => {
            return rewrite_value_arm_op_armmovb_ureg(v)
        }
        OP_ARMMOV_BLOAD => {
            return rewrite_value_arm_op_armmov_bload(v)
        }
        OP_ARMMOV_BLOADIDX => {
            return rewrite_value_arm_op_armmov_bloadidx(v)
        }
        OP_ARMMOV_BREG => {
            return rewrite_value_arm_op_armmov_breg(v)
        }
        OP_ARMMOV_BSTORE => {
            return rewrite_value_arm_op_armmov_bstore(v)
        }
        OP_ARMMOV_BSTOREIDX => {
            return rewrite_value_arm_op_armmov_bstoreidx(v)
        }
        OP_ARMMOV_DLOAD => {
            return rewrite_value_arm_op_armmov_dload(v)
        }
        OP_ARMMOV_DSTORE => {
            return rewrite_value_arm_op_armmov_dstore(v)
        }
        OP_ARMMOV_FLOAD => {
            return rewrite_value_arm_op_armmov_fload(v)
        }
        OP_ARMMOV_FSTORE => {
            return rewrite_value_arm_op_armmov_fstore(v)
        }
        OP_ARMMOVH_ULOAD => {
            return rewrite_value_arm_op_armmovh_uload(v)
        }
        OP_ARMMOVH_ULOADIDX => {
            return rewrite_value_arm_op_armmovh_uloadidx(v)
        }
        OP_ARMMOVH_UREG => {
            return rewrite_value_arm_op_armmovh_ureg(v)
        }
        OP_ARMMOV_HLOAD => {
            return rewrite_value_arm_op_armmov_hload(v)
        }
        OP_ARMMOV_HLOADIDX => {
            return rewrite_value_arm_op_armmov_hloadidx(v)
        }
        OP_ARMMOV_HREG => {
            return rewrite_value_arm_op_armmov_hreg(v)
        }
        OP_ARMMOV_HSTORE => {
            return rewrite_value_arm_op_armmov_hstore(v)
        }
        OP_ARMMOV_HSTOREIDX => {
            return rewrite_value_arm_op_armmov_hstoreidx(v)
        }
        OP_ARMMOV_WLOAD => {
            return rewrite_value_arm_op_armmov_wload(v)
        }
        OP_ARMMOV_WLOADIDX => {
            return rewrite_value_arm_op_armmov_wloadidx(v)
        }
        OP_ARMMOV_WLOADSHIFT_LL => {
            return rewrite_value_arm_op_armmov_wloadshift_ll(v)
        }
        OP_ARMMOV_WLOADSHIFT_RA => {
            return rewrite_value_arm_op_armmov_wloadshift_ra(v)
        }
        OP_ARMMOV_WLOADSHIFT_RL => {
            return rewrite_value_arm_op_armmov_wloadshift_rl(v)
        }
        OP_ARMMOV_WNOP => {
            return rewrite_value_arm_op_armmov_wnop(v)
        }
        OP_ARMMOV_WREG => {
            return rewrite_value_arm_op_armmov_wreg(v)
        }
        OP_ARMMOV_WSTORE => {
            return rewrite_value_arm_op_armmov_wstore(v)
        }
        OP_ARMMOV_WSTOREIDX => {
            return rewrite_value_arm_op_armmov_wstoreidx(v)
        }
        OP_ARMMOV_WSTORESHIFT_LL => {
            return rewrite_value_arm_op_armmov_wstoreshift_ll(v)
        }
        OP_ARMMOV_WSTORESHIFT_RA => {
            return rewrite_value_arm_op_armmov_wstoreshift_ra(v)
        }
        OP_ARMMOV_WSTORESHIFT_RL => {
            return rewrite_value_arm_op_armmov_wstoreshift_rl(v)
        }
        OP_ARMMUL => {
            return rewrite_value_arm_op_armmul(v)
        }
        OP_ARMMULA => {
            return rewrite_value_arm_op_armmula(v)
        }
        OP_ARMMULD => {
            return rewrite_value_arm_op_armmuld(v)
        }
        OP_ARMMULF => {
            return rewrite_value_arm_op_armmulf(v)
        }
        OP_ARMMULS => {
            return rewrite_value_arm_op_armmuls(v)
        }
        OP_ARMMVN => {
            return rewrite_value_arm_op_armmvn(v)
        }
        OP_ARMMV_NSHIFT_LL => {
            return rewrite_value_arm_op_armmv_nshift_ll(v)
        }
        OP_ARMMV_NSHIFT_L_LREG => {
            return rewrite_value_arm_op_armmv_nshift_l_lreg(v)
        }
        OP_ARMMV_NSHIFT_RA => {
            return rewrite_value_arm_op_armmv_nshift_ra(v)
        }
        OP_ARMMV_NSHIFT_R_AREG => {
            return rewrite_value_arm_op_armmv_nshift_r_areg(v)
        }
        OP_ARMMV_NSHIFT_RL => {
            return rewrite_value_arm_op_armmv_nshift_rl(v)
        }
        OP_ARMMV_NSHIFT_R_LREG => {
            return rewrite_value_arm_op_armmv_nshift_r_lreg(v)
        }
        OP_ARMNEGD => {
            return rewrite_value_arm_op_armnegd(v)
        }
        OP_ARMNEGF => {
            return rewrite_value_arm_op_armnegf(v)
        }
        OP_ARMNMULD => {
            return rewrite_value_arm_op_armnmuld(v)
        }
        OP_ARMNMULF => {
            return rewrite_value_arm_op_armnmulf(v)
        }
        OP_ARM_NOT_EQUAL => {
            return rewrite_value_arm_op_arm_not_equal(v)
        }
        OP_ARMOR => {
            return rewrite_value_arm_op_armor(v)
        }
        OP_ARMO_RCONST => {
            return rewrite_value_arm_op_armo_rconst(v)
        }
        OP_ARMO_RSHIFT_LL => {
            return rewrite_value_arm_op_armo_rshift_ll(v)
        }
        OP_ARMO_RSHIFT_L_LREG => {
            return rewrite_value_arm_op_armo_rshift_l_lreg(v)
        }
        OP_ARMO_RSHIFT_RA => {
            return rewrite_value_arm_op_armo_rshift_ra(v)
        }
        OP_ARMO_RSHIFT_R_AREG => {
            return rewrite_value_arm_op_armo_rshift_r_areg(v)
        }
        OP_ARMO_RSHIFT_RL => {
            return rewrite_value_arm_op_armo_rshift_rl(v)
        }
        OP_ARMO_RSHIFT_R_LREG => {
            return rewrite_value_arm_op_armo_rshift_r_lreg(v)
        }
        OP_ARMRSB => {
            return rewrite_value_arm_op_armrsb(v)
        }
        OP_ARMRSB_SSHIFT_LL => {
            return rewrite_value_arm_op_armrsb_sshift_ll(v)
        }
        OP_ARMRSB_SSHIFT_L_LREG => {
            return rewrite_value_arm_op_armrsb_sshift_l_lreg(v)
        }
        OP_ARMRSB_SSHIFT_RA => {
            return rewrite_value_arm_op_armrsb_sshift_ra(v)
        }
        OP_ARMRSB_SSHIFT_R_AREG => {
            return rewrite_value_arm_op_armrsb_sshift_r_areg(v)
        }
        OP_ARMRSB_SSHIFT_RL => {
            return rewrite_value_arm_op_armrsb_sshift_rl(v)
        }
        OP_ARMRSB_SSHIFT_R_LREG => {
            return rewrite_value_arm_op_armrsb_sshift_r_lreg(v)
        }
        OP_ARMRS_BCONST => {
            return rewrite_value_arm_op_armrs_bconst(v)
        }
        OP_ARMRS_BSHIFT_LL => {
            return rewrite_value_arm_op_armrs_bshift_ll(v)
        }
        OP_ARMRS_BSHIFT_L_LREG => {
            return rewrite_value_arm_op_armrs_bshift_l_lreg(v)
        }
        OP_ARMRS_BSHIFT_RA => {
            return rewrite_value_arm_op_armrs_bshift_ra(v)
        }
        OP_ARMRS_BSHIFT_R_AREG => {
            return rewrite_value_arm_op_armrs_bshift_r_areg(v)
        }
        OP_ARMRS_BSHIFT_RL => {
            return rewrite_value_arm_op_armrs_bshift_rl(v)
        }
        OP_ARMRS_BSHIFT_R_LREG => {
            return rewrite_value_arm_op_armrs_bshift_r_lreg(v)
        }
        OP_ARMRS_CCONST => {
            return rewrite_value_arm_op_armrs_cconst(v)
        }
        OP_ARMRS_CSHIFT_LL => {
            return rewrite_value_arm_op_armrs_cshift_ll(v)
        }
        OP_ARMRS_CSHIFT_L_LREG => {
            return rewrite_value_arm_op_armrs_cshift_l_lreg(v)
        }
        OP_ARMRS_CSHIFT_RA => {
            return rewrite_value_arm_op_armrs_cshift_ra(v)
        }
        OP_ARMRS_CSHIFT_R_AREG => {
            return rewrite_value_arm_op_armrs_cshift_r_areg(v)
        }
        OP_ARMRS_CSHIFT_RL => {
            return rewrite_value_arm_op_armrs_cshift_rl(v)
        }
        OP_ARMRS_CSHIFT_R_LREG => {
            return rewrite_value_arm_op_armrs_cshift_r_lreg(v)
        }
        OP_ARMSBC => {
            return rewrite_value_arm_op_armsbc(v)
        }
        OP_ARMSB_CCONST => {
            return rewrite_value_arm_op_armsb_cconst(v)
        }
        OP_ARMSB_CSHIFT_LL => {
            return rewrite_value_arm_op_armsb_cshift_ll(v)
        }
        OP_ARMSB_CSHIFT_L_LREG => {
            return rewrite_value_arm_op_armsb_cshift_l_lreg(v)
        }
        OP_ARMSB_CSHIFT_RA => {
            return rewrite_value_arm_op_armsb_cshift_ra(v)
        }
        OP_ARMSB_CSHIFT_R_AREG => {
            return rewrite_value_arm_op_armsb_cshift_r_areg(v)
        }
        OP_ARMSB_CSHIFT_RL => {
            return rewrite_value_arm_op_armsb_cshift_rl(v)
        }
        OP_ARMSB_CSHIFT_R_LREG => {
            return rewrite_value_arm_op_armsb_cshift_r_lreg(v)
        }
        OP_ARMSLL => {
            return rewrite_value_arm_op_armsll(v)
        }
        OP_ARMSL_LCONST => {
            return rewrite_value_arm_op_armsl_lconst(v)
        }
        OP_ARMSRA => {
            return rewrite_value_arm_op_armsra(v)
        }
        OP_ARMSR_ACOND => {
            return rewrite_value_arm_op_armsr_acond(v)
        }
        OP_ARMSR_ACONST => {
            return rewrite_value_arm_op_armsr_aconst(v)
        }
        OP_ARMSRL => {
            return rewrite_value_arm_op_armsrl(v)
        }
        OP_ARMSR_LCONST => {
            return rewrite_value_arm_op_armsr_lconst(v)
        }
        OP_ARMSRR => {
            return rewrite_value_arm_op_armsrr(v)
        }
        OP_ARMSUB => {
            return rewrite_value_arm_op_armsub(v)
        }
        OP_ARMSUBD => {
            return rewrite_value_arm_op_armsubd(v)
        }
        OP_ARMSUBF => {
            return rewrite_value_arm_op_armsubf(v)
        }
        OP_ARMSUBS => {
            return rewrite_value_arm_op_armsubs(v)
        }
        OP_ARMSUB_SSHIFT_LL => {
            return rewrite_value_arm_op_armsub_sshift_ll(v)
        }
        OP_ARMSUB_SSHIFT_L_LREG => {
            return rewrite_value_arm_op_armsub_sshift_l_lreg(v)
        }
        OP_ARMSUB_SSHIFT_RA => {
            return rewrite_value_arm_op_armsub_sshift_ra(v)
        }
        OP_ARMSUB_SSHIFT_R_AREG => {
            return rewrite_value_arm_op_armsub_sshift_r_areg(v)
        }
        OP_ARMSUB_SSHIFT_RL => {
            return rewrite_value_arm_op_armsub_sshift_rl(v)
        }
        OP_ARMSUB_SSHIFT_R_LREG => {
            return rewrite_value_arm_op_armsub_sshift_r_lreg(v)
        }
        OP_ARMSU_BCONST => {
            return rewrite_value_arm_op_armsu_bconst(v)
        }
        OP_ARMSU_BSHIFT_LL => {
            return rewrite_value_arm_op_armsu_bshift_ll(v)
        }
        OP_ARMSU_BSHIFT_L_LREG => {
            return rewrite_value_arm_op_armsu_bshift_l_lreg(v)
        }
        OP_ARMSU_BSHIFT_RA => {
            return rewrite_value_arm_op_armsu_bshift_ra(v)
        }
        OP_ARMSU_BSHIFT_R_AREG => {
            return rewrite_value_arm_op_armsu_bshift_r_areg(v)
        }
        OP_ARMSU_BSHIFT_RL => {
            return rewrite_value_arm_op_armsu_bshift_rl(v)
        }
        OP_ARMSU_BSHIFT_R_LREG => {
            return rewrite_value_arm_op_armsu_bshift_r_lreg(v)
        }
        OP_ARMTEQ => {
            return rewrite_value_arm_op_armteq(v)
        }
        OP_ARMTE_QCONST => {
            return rewrite_value_arm_op_armte_qconst(v)
        }
        OP_ARMTE_QSHIFT_LL => {
            return rewrite_value_arm_op_armte_qshift_ll(v)
        }
        OP_ARMTE_QSHIFT_L_LREG => {
            return rewrite_value_arm_op_armte_qshift_l_lreg(v)
        }
        OP_ARMTE_QSHIFT_RA => {
            return rewrite_value_arm_op_armte_qshift_ra(v)
        }
        OP_ARMTE_QSHIFT_R_AREG => {
            return rewrite_value_arm_op_armte_qshift_r_areg(v)
        }
        OP_ARMTE_QSHIFT_RL => {
            return rewrite_value_arm_op_armte_qshift_rl(v)
        }
        OP_ARMTE_QSHIFT_R_LREG => {
            return rewrite_value_arm_op_armte_qshift_r_lreg(v)
        }
        OP_ARMTST => {
            return rewrite_value_arm_op_armtst(v)
        }
        OP_ARMTS_TCONST => {
            return rewrite_value_arm_op_armts_tconst(v)
        }
        OP_ARMTS_TSHIFT_LL => {
            return rewrite_value_arm_op_armts_tshift_ll(v)
        }
        OP_ARMTS_TSHIFT_L_LREG => {
            return rewrite_value_arm_op_armts_tshift_l_lreg(v)
        }
        OP_ARMTS_TSHIFT_RA => {
            return rewrite_value_arm_op_armts_tshift_ra(v)
        }
        OP_ARMTS_TSHIFT_R_AREG => {
            return rewrite_value_arm_op_armts_tshift_r_areg(v)
        }
        OP_ARMTS_TSHIFT_RL => {
            return rewrite_value_arm_op_armts_tshift_rl(v)
        }
        OP_ARMTS_TSHIFT_R_LREG => {
            return rewrite_value_arm_op_armts_tshift_r_lreg(v)
        }
        OP_ARMXOR => {
            return rewrite_value_arm_op_armxor(v)
        }
        OP_ARMXO_RCONST => {
            return rewrite_value_arm_op_armxo_rconst(v)
        }
        OP_ARMXO_RSHIFT_LL => {
            return rewrite_value_arm_op_armxo_rshift_ll(v)
        }
        OP_ARMXO_RSHIFT_L_LREG => {
            return rewrite_value_arm_op_armxo_rshift_l_lreg(v)
        }
        OP_ARMXO_RSHIFT_RA => {
            return rewrite_value_arm_op_armxo_rshift_ra(v)
        }
        OP_ARMXO_RSHIFT_R_AREG => {
            return rewrite_value_arm_op_armxo_rshift_r_areg(v)
        }
        OP_ARMXO_RSHIFT_RL => {
            return rewrite_value_arm_op_armxo_rshift_rl(v)
        }
        OP_ARMXO_RSHIFT_R_LREG => {
            return rewrite_value_arm_op_armxo_rshift_r_lreg(v)
        }
        OP_ARMXO_RSHIFT_RR => {
            return rewrite_value_arm_op_armxo_rshift_rr(v)
        }
        OP_ABS => {
            v.op = OP_ARMABSD
            return true
        }
        OP_ADD16 => {
            v.op = OP_ARMADD
            return true
        }
        OP_ADD32 => {
            v.op = OP_ARMADD
            return true
        }
        OP_ADD32_F => {
            v.op = OP_ARMADDF
            return true
        }
        OP_ADD32CARRY => {
            v.op = OP_ARMADDS
            return true
        }
        OP_ADD32CARRYWITHCARRY => {
            v.op = OP_ARMADCS
            return true
        }
        OP_ADD32WITHCARRY => {
            v.op = OP_ARMADC
            return true
        }
        OP_ADD64_F => {
            v.op = OP_ARMADDD
            return true
        }
        OP_ADD8 => {
            v.op = OP_ARMADD
            return true
        }
        OP_ADD_PTR => {
            v.op = OP_ARMADD
            return true
        }
        OP_ADDR => {
            return rewrite_value_arm_op_addr(v)
        }
        OP_AND16 => {
            v.op = OP_ARMAND
            return true
        }
        OP_AND32 => {
            v.op = OP_ARMAND
            return true
        }
        OP_AND8 => {
            v.op = OP_ARMAND
            return true
        }
        OP_AND_B => {
            v.op = OP_ARMAND
            return true
        }
        OP_AVG32U => {
            return rewrite_value_arm_op_avg32u(v)
        }
        OP_BIT_LEN16 => {
            return rewrite_value_arm_op_bit_len16(v)
        }
        OP_BIT_LEN32 => {
            return rewrite_value_arm_op_bit_len32(v)
        }
        OP_BIT_LEN8 => {
            return rewrite_value_arm_op_bit_len8(v)
        }
        OP_BSWAP32 => {
            return rewrite_value_arm_op_bswap32(v)
        }
        OP_CLOSURE_CALL => {
            v.op = OP_ARMCAL_LCLOSURE
            return true
        }
        OP_COM16 => {
            v.op = OP_ARMMVN
            return true
        }
        OP_COM32 => {
            v.op = OP_ARMMVN
            return true
        }
        OP_COM8 => {
            v.op = OP_ARMMVN
            return true
        }
        OP_CONST16 => {
            return rewrite_value_arm_op_const16(v)
        }
        OP_CONST32 => {
            return rewrite_value_arm_op_const32(v)
        }
        OP_CONST32_F => {
            return rewrite_value_arm_op_const32_f(v)
        }
        OP_CONST64_F => {
            return rewrite_value_arm_op_const64_f(v)
        }
        OP_CONST8 => {
            return rewrite_value_arm_op_const8(v)
        }
        OP_CONST_BOOL => {
            return rewrite_value_arm_op_const_bool(v)
        }
        OP_CONST_NIL => {
            return rewrite_value_arm_op_const_nil(v)
        }
        OP_CTZ16 => {
            return rewrite_value_arm_op_ctz16(v)
        }
        OP_CTZ16_NON_ZERO => {
            v.op = OP_CTZ32
            return true
        }
        OP_CTZ32 => {
            return rewrite_value_arm_op_ctz32(v)
        }
        OP_CTZ32_NON_ZERO => {
            v.op = OP_CTZ32
            return true
        }
        OP_CTZ8 => {
            return rewrite_value_arm_op_ctz8(v)
        }
        OP_CTZ8_NON_ZERO => {
            v.op = OP_CTZ32
            return true
        }
        OP_CVT32_FTO32 => {
            v.op = OP_ARMMOVFW
            return true
        }
        OP_CVT32_FTO32_U => {
            v.op = OP_ARMMOVFWU
            return true
        }
        OP_CVT32_FTO64_F => {
            v.op = OP_ARMMOVFD
            return true
        }
        OP_CVT32_UTO32_F => {
            v.op = OP_ARMMOVWUF
            return true
        }
        OP_CVT32_UTO64_F => {
            v.op = OP_ARMMOVWUD
            return true
        }
        OP_CVT32TO32_F => {
            v.op = OP_ARMMOVWF
            return true
        }
        OP_CVT32TO64_F => {
            v.op = OP_ARMMOVWD
            return true
        }
        OP_CVT64_FTO32 => {
            v.op = OP_ARMMOVDW
            return true
        }
        OP_CVT64_FTO32_F => {
            v.op = OP_ARMMOVDF
            return true
        }
        OP_CVT64_FTO32_U => {
            v.op = OP_ARMMOVDWU
            return true
        }
        OP_CVT_BOOL_TO_UINT8 => {
            v.op = OP_COPY
            return true
        }
        OP_DIV16 => {
            return rewrite_value_arm_op_div16(v)
        }
        OP_DIV16U => {
            return rewrite_value_arm_op_div16u(v)
        }
        OP_DIV32 => {
            return rewrite_value_arm_op_div32(v)
        }
        OP_DIV32_F => {
            v.op = OP_ARMDIVF
            return true
        }
        OP_DIV32U => {
            return rewrite_value_arm_op_div32u(v)
        }
        OP_DIV64_F => {
            v.op = OP_ARMDIVD
            return true
        }
        OP_DIV8 => {
            return rewrite_value_arm_op_div8(v)
        }
        OP_DIV8U => {
            return rewrite_value_arm_op_div8u(v)
        }
        OP_EQ16 => {
            return rewrite_value_arm_op_eq16(v)
        }
        OP_EQ32 => {
            return rewrite_value_arm_op_eq32(v)
        }
        OP_EQ32_F => {
            return rewrite_value_arm_op_eq32_f(v)
        }
        OP_EQ64_F => {
            return rewrite_value_arm_op_eq64_f(v)
        }
        OP_EQ8 => {
            return rewrite_value_arm_op_eq8(v)
        }
        OP_EQ_B => {
            return rewrite_value_arm_op_eq_b(v)
        }
        OP_EQ_PTR => {
            return rewrite_value_arm_op_eq_ptr(v)
        }
        OP_FMA => {
            return rewrite_value_arm_op_fma(v)
        }
        OP_GET_CALLER_PC => {
            v.op = OP_ARM_LOWERED_GET_CALLER_PC
            return true
        }
        OP_GET_CALLER_SP => {
            v.op = OP_ARM_LOWERED_GET_CALLER_SP
            return true
        }
        OP_GET_CLOSURE_PTR => {
            v.op = OP_ARM_LOWERED_GET_CLOSURE_PTR
            return true
        }
        OP_HMUL32 => {
            v.op = OP_ARMHMUL
            return true
        }
        OP_HMUL32U => {
            v.op = OP_ARMHMULU
            return true
        }
        OP_INTER_CALL => {
            v.op = OP_ARMCAL_LINTER
            return true
        }
        OP_IS_IN_BOUNDS => {
            return rewrite_value_arm_op_is_in_bounds(v)
        }
        OP_IS_NON_NIL => {
            return rewrite_value_arm_op_is_non_nil(v)
        }
        OP_IS_SLICE_IN_BOUNDS => {
            return rewrite_value_arm_op_is_slice_in_bounds(v)
        }
        OP_LEQ16 => {
            return rewrite_value_arm_op_leq16(v)
        }
        OP_LEQ16_U => {
            return rewrite_value_arm_op_leq16_u(v)
        }
        OP_LEQ32 => {
            return rewrite_value_arm_op_leq32(v)
        }
        OP_LEQ32_F => {
            return rewrite_value_arm_op_leq32_f(v)
        }
        OP_LEQ32_U => {
            return rewrite_value_arm_op_leq32_u(v)
        }
        OP_LEQ64_F => {
            return rewrite_value_arm_op_leq64_f(v)
        }
        OP_LEQ8 => {
            return rewrite_value_arm_op_leq8(v)
        }
        OP_LEQ8_U => {
            return rewrite_value_arm_op_leq8_u(v)
        }
        OP_LESS16 => {
            return rewrite_value_arm_op_less16(v)
        }
        OP_LESS16_U => {
            return rewrite_value_arm_op_less16_u(v)
        }
        OP_LESS32 => {
            return rewrite_value_arm_op_less32(v)
        }
        OP_LESS32_F => {
            return rewrite_value_arm_op_less32_f(v)
        }
        OP_LESS32_U => {
            return rewrite_value_arm_op_less32_u(v)
        }
        OP_LESS64_F => {
            return rewrite_value_arm_op_less64_f(v)
        }
        OP_LESS8 => {
            return rewrite_value_arm_op_less8(v)
        }
        OP_LESS8_U => {
            return rewrite_value_arm_op_less8_u(v)
        }
        OP_LOAD => {
            return rewrite_value_arm_op_load(v)
        }
        OP_LOCAL_ADDR => {
            return rewrite_value_arm_op_local_addr(v)
        }
        OP_LSH16X16 => {
            return rewrite_value_arm_op_lsh16x16(v)
        }
        OP_LSH16X32 => {
            return rewrite_value_arm_op_lsh16x32(v)
        }
        OP_LSH16X64 => {
            return rewrite_value_arm_op_lsh16x64(v)
        }
        OP_LSH16X8 => {
            return rewrite_value_arm_op_lsh16x8(v)
        }
        OP_LSH32X16 => {
            return rewrite_value_arm_op_lsh32x16(v)
        }
        OP_LSH32X32 => {
            return rewrite_value_arm_op_lsh32x32(v)
        }
        OP_LSH32X64 => {
            return rewrite_value_arm_op_lsh32x64(v)
        }
        OP_LSH32X8 => {
            return rewrite_value_arm_op_lsh32x8(v)
        }
        OP_LSH8X16 => {
            return rewrite_value_arm_op_lsh8x16(v)
        }
        OP_LSH8X32 => {
            return rewrite_value_arm_op_lsh8x32(v)
        }
        OP_LSH8X64 => {
            return rewrite_value_arm_op_lsh8x64(v)
        }
        OP_LSH8X8 => {
            return rewrite_value_arm_op_lsh8x8(v)
        }
        OP_MOD16 => {
            return rewrite_value_arm_op_mod16(v)
        }
        OP_MOD16U => {
            return rewrite_value_arm_op_mod16u(v)
        }
        OP_MOD32 => {
            return rewrite_value_arm_op_mod32(v)
        }
        OP_MOD32U => {
            return rewrite_value_arm_op_mod32u(v)
        }
        OP_MOD8 => {
            return rewrite_value_arm_op_mod8(v)
        }
        OP_MOD8U => {
            return rewrite_value_arm_op_mod8u(v)
        }
        OP_MOVE => {
            return rewrite_value_arm_op_move(v)
        }
        OP_MUL16 => {
            v.op = OP_ARMMUL
            return true
        }
        OP_MUL32 => {
            v.op = OP_ARMMUL
            return true
        }
        OP_MUL32_F => {
            v.op = OP_ARMMULF
            return true
        }
        OP_MUL32UHILO => {
            v.op = OP_ARMMULLU
            return true
        }
        OP_MUL64_F => {
            v.op = OP_ARMMULD
            return true
        }
        OP_MUL8 => {
            v.op = OP_ARMMUL
            return true
        }
        OP_NEG16 => {
            return rewrite_value_arm_op_neg16(v)
        }
        OP_NEG32 => {
            return rewrite_value_arm_op_neg32(v)
        }
        OP_NEG32_F => {
            v.op = OP_ARMNEGF
            return true
        }
        OP_NEG64_F => {
            v.op = OP_ARMNEGD
            return true
        }
        OP_NEG8 => {
            return rewrite_value_arm_op_neg8(v)
        }
        OP_NEQ16 => {
            return rewrite_value_arm_op_neq16(v)
        }
        OP_NEQ32 => {
            return rewrite_value_arm_op_neq32(v)
        }
        OP_NEQ32_F => {
            return rewrite_value_arm_op_neq32_f(v)
        }
        OP_NEQ64_F => {
            return rewrite_value_arm_op_neq64_f(v)
        }
        OP_NEQ8 => {
            return rewrite_value_arm_op_neq8(v)
        }
        OP_NEQ_B => {
            v.op = OP_ARMXOR
            return true
        }
        OP_NEQ_PTR => {
            return rewrite_value_arm_op_neq_ptr(v)
        }
        OP_NIL_CHECK => {
            v.op = OP_ARM_LOWERED_NIL_CHECK
            return true
        }
        OP_NOT => {
            return rewrite_value_arm_op_not(v)
        }
        OP_OFF_PTR => {
            return rewrite_value_arm_op_off_ptr(v)
        }
        OP_OR16 => {
            v.op = OP_ARMOR
            return true
        }
        OP_OR32 => {
            v.op = OP_ARMOR
            return true
        }
        OP_OR8 => {
            v.op = OP_ARMOR
            return true
        }
        OP_OR_B => {
            v.op = OP_ARMOR
            return true
        }
        OP_PANIC_BOUNDS => {
            v.op = OP_ARM_LOWERED_PANIC_BOUNDS_RR
            return true
        }
        OP_PANIC_EXTEND => {
            v.op = OP_ARM_LOWERED_PANIC_EXTEND_RR
            return true
        }
        OP_ROTATE_LEFT16 => {
            return rewrite_value_arm_op_rotate_left16(v)
        }
        OP_ROTATE_LEFT32 => {
            return rewrite_value_arm_op_rotate_left32(v)
        }
        OP_ROTATE_LEFT8 => {
            return rewrite_value_arm_op_rotate_left8(v)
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
            return rewrite_value_arm_op_rsh16_ux16(v)
        }
        OP_RSH16_UX32 => {
            return rewrite_value_arm_op_rsh16_ux32(v)
        }
        OP_RSH16_UX64 => {
            return rewrite_value_arm_op_rsh16_ux64(v)
        }
        OP_RSH16_UX8 => {
            return rewrite_value_arm_op_rsh16_ux8(v)
        }
        OP_RSH16X16 => {
            return rewrite_value_arm_op_rsh16x16(v)
        }
        OP_RSH16X32 => {
            return rewrite_value_arm_op_rsh16x32(v)
        }
        OP_RSH16X64 => {
            return rewrite_value_arm_op_rsh16x64(v)
        }
        OP_RSH16X8 => {
            return rewrite_value_arm_op_rsh16x8(v)
        }
        OP_RSH32_UX16 => {
            return rewrite_value_arm_op_rsh32_ux16(v)
        }
        OP_RSH32_UX32 => {
            return rewrite_value_arm_op_rsh32_ux32(v)
        }
        OP_RSH32_UX64 => {
            return rewrite_value_arm_op_rsh32_ux64(v)
        }
        OP_RSH32_UX8 => {
            return rewrite_value_arm_op_rsh32_ux8(v)
        }
        OP_RSH32X16 => {
            return rewrite_value_arm_op_rsh32x16(v)
        }
        OP_RSH32X32 => {
            return rewrite_value_arm_op_rsh32x32(v)
        }
        OP_RSH32X64 => {
            return rewrite_value_arm_op_rsh32x64(v)
        }
        OP_RSH32X8 => {
            return rewrite_value_arm_op_rsh32x8(v)
        }
        OP_RSH8_UX16 => {
            return rewrite_value_arm_op_rsh8_ux16(v)
        }
        OP_RSH8_UX32 => {
            return rewrite_value_arm_op_rsh8_ux32(v)
        }
        OP_RSH8_UX64 => {
            return rewrite_value_arm_op_rsh8_ux64(v)
        }
        OP_RSH8_UX8 => {
            return rewrite_value_arm_op_rsh8_ux8(v)
        }
        OP_RSH8X16 => {
            return rewrite_value_arm_op_rsh8x16(v)
        }
        OP_RSH8X32 => {
            return rewrite_value_arm_op_rsh8x32(v)
        }
        OP_RSH8X64 => {
            return rewrite_value_arm_op_rsh8x64(v)
        }
        OP_RSH8X8 => {
            return rewrite_value_arm_op_rsh8x8(v)
        }
        OP_SELECT0 => {
            return rewrite_value_arm_op_select0(v)
        }
        OP_SELECT1 => {
            return rewrite_value_arm_op_select1(v)
        }
        OP_SIGN_EXT16TO32 => {
            v.op = OP_ARMMOV_HREG
            return true
        }
        OP_SIGN_EXT8TO16 => {
            v.op = OP_ARMMOV_BREG
            return true
        }
        OP_SIGN_EXT8TO32 => {
            v.op = OP_ARMMOV_BREG
            return true
        }
        OP_SIGNMASK => {
            return rewrite_value_arm_op_signmask(v)
        }
        OP_SLICEMASK => {
            return rewrite_value_arm_op_slicemask(v)
        }
        OP_SQRT => {
            v.op = OP_ARMSQRTD
            return true
        }
        OP_SQRT32 => {
            v.op = OP_ARMSQRTF
            return true
        }
        OP_STATIC_CALL => {
            v.op = OP_ARMCAL_LSTATIC
            return true
        }
        OP_STORE => {
            return rewrite_value_arm_op_store(v)
        }
        OP_SUB16 => {
            v.op = OP_ARMSUB
            return true
        }
        OP_SUB32 => {
            v.op = OP_ARMSUB
            return true
        }
        OP_SUB32_F => {
            v.op = OP_ARMSUBF
            return true
        }
        OP_SUB32CARRY => {
            v.op = OP_ARMSUBS
            return true
        }
        OP_SUB32WITHCARRY => {
            v.op = OP_ARMSBC
            return true
        }
        OP_SUB64_F => {
            v.op = OP_ARMSUBD
            return true
        }
        OP_SUB8 => {
            v.op = OP_ARMSUB
            return true
        }
        OP_SUB_PTR => {
            v.op = OP_ARMSUB
            return true
        }
        OP_TAIL_CALL => {
            v.op = OP_ARMCAL_LTAIL
            return true
        }
        OP_TAIL_CALL_INTER => {
            v.op = OP_ARMCAL_LTAILINTER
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
            v.op = OP_ARM_LOWERED_WB
            return true
        }
        OP_XOR16 => {
            v.op = OP_ARMXOR
            return true
        }
        OP_XOR32 => {
            v.op = OP_ARMXOR
            return true
        }
        OP_XOR8 => {
            v.op = OP_ARMXOR
            return true
        }
        OP_ZERO => {
            return rewrite_value_arm_op_zero(v)
        }
        OP_ZERO_EXT16TO32 => {
            v.op = OP_ARMMOVH_UREG
            return true
        }
        OP_ZERO_EXT8TO16 => {
            v.op = OP_ARMMOVB_UREG
            return true
        }
        OP_ZERO_EXT8TO32 => {
            v.op = OP_ARMMOVB_UREG
            return true
        }
        OP_ZEROMASK => {
            return rewrite_value_arm_op_zeromask(v)
        }
    }
    return false
}

//go:linkname rewrite_value_arm_op_armadc cmd/compile/internal/ssa.rewriteValueARM_OpARMADC
function rewrite_value_arm_op_armadc(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                if v_0.op != OP_ARMMOV_WCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int32(v_0.aux_int)
                let x = v_1
                let flags = v_2
                v.reset(OP_ARMAD_CCONST)
                v.aux_int = int32_to_aux_int(c)
                v.add_arg2(x, flags)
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
                if v_1.op != OP_ARMSL_LCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int32(v_1.aux_int)
                let y = v_1.args[0]
                let flags = v_2
                v.reset(OP_ARMAD_CSHIFT_LL)
                v.aux_int = int32_to_aux_int(c)
                v.add_arg3(x, y, flags)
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
                if v_1.op != OP_ARMSR_LCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int32(v_1.aux_int)
                let y = v_1.args[0]
                let flags = v_2
                v.reset(OP_ARMAD_CSHIFT_RL)
                v.aux_int = int32_to_aux_int(c)
                v.add_arg3(x, y, flags)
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
                if v_1.op != OP_ARMSR_ACONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int32(v_1.aux_int)
                let y = v_1.args[0]
                let flags = v_2
                v.reset(OP_ARMAD_CSHIFT_RA)
                v.aux_int = int32_to_aux_int(c)
                v.add_arg3(x, y, flags)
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
                if v_1.op != OP_ARMSLL {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let z = v_1.args[1]
                let y = v_1.args[0]
                let flags = v_2
                v.reset(OP_ARMAD_CSHIFT_L_LREG)
                v.add_arg4(x, y, z, flags)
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
                if v_1.op != OP_ARMSRL {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let z = v_1.args[1]
                let y = v_1.args[0]
                let flags = v_2
                v.reset(OP_ARMAD_CSHIFT_R_LREG)
                v.add_arg4(x, y, z, flags)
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
                if v_1.op != OP_ARMSRA {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let z = v_1.args[1]
                let y = v_1.args[0]
                let flags = v_2
                v.reset(OP_ARMAD_CSHIFT_R_AREG)
                v.add_arg4(x, y, z, flags)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    return false
}

//go:linkname rewrite_value_arm_op_armad_cconst cmd/compile/internal/ssa.rewriteValueARM_OpARMADCconst
function rewrite_value_arm_op_armad_cconst(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_ARMAD_DCONST {
            break
        }
        let d = aux_int_to_int32(v_0.aux_int)
        let x = v_0.args[0]
        let flags = v_1
        v.reset(OP_ARMAD_CCONST)
        v.aux_int = int32_to_aux_int(c + d)
        v.add_arg2(x, flags)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_ARMSU_BCONST {
            break
        }
        let d = aux_int_to_int32(v_0.aux_int)
        let x = v_0.args[0]
        let flags = v_1
        v.reset(OP_ARMAD_CCONST)
        v.aux_int = int32_to_aux_int(c - d)
        v.add_arg2(x, flags)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armad_cshift_ll cmd/compile/internal/ssa.rewriteValueARM_OpARMADCshiftLL
function rewrite_value_arm_op_armad_cshift_ll(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let d = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        let flags = v_2
        v.reset(OP_ARMAD_CCONST)
        v.aux_int = int32_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSL_LCONST, x.type)
        v0.aux_int = int32_to_aux_int(d)
        v0.add_arg(x)
        v.add_arg2(v0, flags)
        return true
    }
    loop {
        let d = aux_int_to_int32(v.aux_int)
        let x = v_0
        if v_1.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        let flags = v_2
        v.reset(OP_ARMAD_CCONST)
        v.aux_int = int32_to_aux_int(c << (d as uint64))
        v.add_arg2(x, flags)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armad_cshift_l_lreg cmd/compile/internal/ssa.rewriteValueARM_OpARMADCshiftLLreg
function rewrite_value_arm_op_armad_cshift_l_lreg(mutable v: &Value) -> boolean {
    let v_3 = v.args[3]
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        let y = v_2
        let flags = v_3
        v.reset(OP_ARMAD_CCONST)
        v.aux_int = int32_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSLL, x.type)
        v0.add_arg2(x, y)
        v.add_arg2(v0, flags)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if v_2.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_2.aux_int)
        let flags = v_3
        if not (0 <= c and c < 32) {
            break
        }
        v.reset(OP_ARMAD_CSHIFT_LL)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg3(x, y, flags)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armad_cshift_ra cmd/compile/internal/ssa.rewriteValueARM_OpARMADCshiftRA
function rewrite_value_arm_op_armad_cshift_ra(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let d = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        let flags = v_2
        v.reset(OP_ARMAD_CCONST)
        v.aux_int = int32_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSR_ACONST, x.type)
        v0.aux_int = int32_to_aux_int(d)
        v0.add_arg(x)
        v.add_arg2(v0, flags)
        return true
    }
    loop {
        let d = aux_int_to_int32(v.aux_int)
        let x = v_0
        if v_1.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        let flags = v_2
        v.reset(OP_ARMAD_CCONST)
        v.aux_int = int32_to_aux_int(c >> (d as uint64))
        v.add_arg2(x, flags)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armad_cshift_r_areg cmd/compile/internal/ssa.rewriteValueARM_OpARMADCshiftRAreg
function rewrite_value_arm_op_armad_cshift_r_areg(mutable v: &Value) -> boolean {
    let v_3 = v.args[3]
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        let y = v_2
        let flags = v_3
        v.reset(OP_ARMAD_CCONST)
        v.aux_int = int32_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSRA, x.type)
        v0.add_arg2(x, y)
        v.add_arg2(v0, flags)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if v_2.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_2.aux_int)
        let flags = v_3
        if not (0 <= c and c < 32) {
            break
        }
        v.reset(OP_ARMAD_CSHIFT_RA)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg3(x, y, flags)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armad_cshift_rl cmd/compile/internal/ssa.rewriteValueARM_OpARMADCshiftRL
function rewrite_value_arm_op_armad_cshift_rl(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let d = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        let flags = v_2
        v.reset(OP_ARMAD_CCONST)
        v.aux_int = int32_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSR_LCONST, x.type)
        v0.aux_int = int32_to_aux_int(d)
        v0.add_arg(x)
        v.add_arg2(v0, flags)
        return true
    }
    loop {
        let d = aux_int_to_int32(v.aux_int)
        let x = v_0
        if v_1.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        let flags = v_2
        v.reset(OP_ARMAD_CCONST)
        v.aux_int = int32_to_aux_int(((c as uint32) >> (d as uint64)) as int32)
        v.add_arg2(x, flags)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armad_cshift_r_lreg cmd/compile/internal/ssa.rewriteValueARM_OpARMADCshiftRLreg
function rewrite_value_arm_op_armad_cshift_r_lreg(mutable v: &Value) -> boolean {
    let v_3 = v.args[3]
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        let y = v_2
        let flags = v_3
        v.reset(OP_ARMAD_CCONST)
        v.aux_int = int32_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSRL, x.type)
        v0.add_arg2(x, y)
        v.add_arg2(v0, flags)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if v_2.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_2.aux_int)
        let flags = v_3
        if not (0 <= c and c < 32) {
            break
        }
        v.reset(OP_ARMAD_CSHIFT_RL)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg3(x, y, flags)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armadd cmd/compile/internal/ssa.rewriteValueARM_OpARMADD
function rewrite_value_arm_op_armadd(mutable v: &Value) -> boolean {
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    let mutable b = v.block
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                if v_1.op != OP_ARMMOV_WCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let mutable t = v_1.type
                let c = aux_int_to_int32(v_1.aux_int)
                if not (not t.is_ptr()) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_ARMAD_DCONST)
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
                if v_1.op != OP_ARMSL_LCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int32(v_1.aux_int)
                let y = v_1.args[0]
                v.reset(OP_ARMAD_DSHIFT_LL)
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
                if v_1.op != OP_ARMSR_LCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int32(v_1.aux_int)
                let y = v_1.args[0]
                v.reset(OP_ARMAD_DSHIFT_RL)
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
                if v_1.op != OP_ARMSR_ACONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int32(v_1.aux_int)
                let y = v_1.args[0]
                v.reset(OP_ARMAD_DSHIFT_RA)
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
                if v_1.op != OP_ARMSLL {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let z = v_1.args[1]
                let y = v_1.args[0]
                v.reset(OP_ARMAD_DSHIFT_L_LREG)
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
                let x = v_0
                if v_1.op != OP_ARMSRL {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let z = v_1.args[1]
                let y = v_1.args[0]
                v.reset(OP_ARMAD_DSHIFT_R_LREG)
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
                let x = v_0
                if v_1.op != OP_ARMSRA {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let z = v_1.args[1]
                let y = v_1.args[0]
                v.reset(OP_ARMAD_DSHIFT_R_AREG)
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
                let x = v_0
                if v_1.op != OP_ARMRS_BCONST or aux_int_to_int32(v_1.aux_int) != 0 {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let y = v_1.args[0]
                v.reset(OP_ARMSUB)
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
                if v_0.op != OP_ARMRS_BCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int32(v_0.aux_int)
                let x = v_0.args[0]
                if v_1.op != OP_ARMRS_BCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let d = aux_int_to_int32(v_1.aux_int)
                let y = v_1.args[0]
                v.reset(OP_ARMRS_BCONST)
                v.aux_int = int32_to_aux_int(c + d)
                let mutable v0 = b.new_value0(v.pos, OP_ARMADD, t)
                v0.add_arg2(x, y)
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
                if v_0.op != OP_ARMMUL {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let y = v_0.args[1]
                let x = v_0.args[0]
                let a = v_1
                v.reset(OP_ARMMULA)
                v.add_arg3(x, y, a)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    return false
}

//go:linkname rewrite_value_arm_op_armaddd cmd/compile/internal/ssa.rewriteValueARM_OpARMADDD
function rewrite_value_arm_op_armaddd(mutable v: &Value) -> boolean {
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let a = v_0
                if v_1.op != OP_ARMMULD {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let y = v_1.args[1]
                let x = v_1.args[0]
                if not (a.uses == 1 and buildcfg::goarm.version >= 6) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_ARMMULAD)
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
                if v_1.op != OP_ARMNMULD {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let y = v_1.args[1]
                let x = v_1.args[0]
                if not (a.uses == 1 and buildcfg::goarm.version >= 6) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_ARMMULSD)
                v.add_arg3(a, x, y)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    return false
}

//go:linkname rewrite_value_arm_op_armaddf cmd/compile/internal/ssa.rewriteValueARM_OpARMADDF
function rewrite_value_arm_op_armaddf(mutable v: &Value) -> boolean {
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let a = v_0
                if v_1.op != OP_ARMMULF {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let y = v_1.args[1]
                let x = v_1.args[0]
                if not (a.uses == 1 and buildcfg::goarm.version >= 6) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_ARMMULAF)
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
                if v_1.op != OP_ARMNMULF {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let y = v_1.args[1]
                let x = v_1.args[0]
                if not (a.uses == 1 and buildcfg::goarm.version >= 6) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_ARMMULSF)
                v.add_arg3(a, x, y)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    return false
}

//go:linkname rewrite_value_arm_op_armadds cmd/compile/internal/ssa.rewriteValueARM_OpARMADDS
function rewrite_value_arm_op_armadds(mutable v: &Value) -> boolean {
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                if v_1.op != OP_ARMMOV_WCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int32(v_1.aux_int)
                v.reset(OP_ARMADD_SCONST)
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
                if v_1.op != OP_ARMSL_LCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int32(v_1.aux_int)
                let y = v_1.args[0]
                v.reset(OP_ARMADD_SSHIFT_LL)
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
                if v_1.op != OP_ARMSR_LCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int32(v_1.aux_int)
                let y = v_1.args[0]
                v.reset(OP_ARMADD_SSHIFT_RL)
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
                if v_1.op != OP_ARMSR_ACONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int32(v_1.aux_int)
                let y = v_1.args[0]
                v.reset(OP_ARMADD_SSHIFT_RA)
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
                if v_1.op != OP_ARMSLL {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let z = v_1.args[1]
                let y = v_1.args[0]
                v.reset(OP_ARMADD_SSHIFT_L_LREG)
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
                let x = v_0
                if v_1.op != OP_ARMSRL {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let z = v_1.args[1]
                let y = v_1.args[0]
                v.reset(OP_ARMADD_SSHIFT_R_LREG)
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
                let x = v_0
                if v_1.op != OP_ARMSRA {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let z = v_1.args[1]
                let y = v_1.args[0]
                v.reset(OP_ARMADD_SSHIFT_R_AREG)
                v.add_arg3(x, y, z)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    return false
}

//go:linkname rewrite_value_arm_op_armadd_sshift_ll cmd/compile/internal/ssa.rewriteValueARM_OpARMADDSshiftLL
function rewrite_value_arm_op_armadd_sshift_ll(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let d = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        v.reset(OP_ARMADD_SCONST)
        v.aux_int = int32_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSL_LCONST, x.type)
        v0.aux_int = int32_to_aux_int(d)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    loop {
        let d = aux_int_to_int32(v.aux_int)
        let x = v_0
        if v_1.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        v.reset(OP_ARMADD_SCONST)
        v.aux_int = int32_to_aux_int(c << (d as uint64))
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armadd_sshift_l_lreg cmd/compile/internal/ssa.rewriteValueARM_OpARMADDSshiftLLreg
function rewrite_value_arm_op_armadd_sshift_l_lreg(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        let y = v_2
        v.reset(OP_ARMADD_SCONST)
        v.aux_int = int32_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSLL, x.type)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if v_2.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_2.aux_int)
        if not (0 <= c and c < 32) {
            break
        }
        v.reset(OP_ARMADD_SSHIFT_LL)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armadd_sshift_ra cmd/compile/internal/ssa.rewriteValueARM_OpARMADDSshiftRA
function rewrite_value_arm_op_armadd_sshift_ra(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let d = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        v.reset(OP_ARMADD_SCONST)
        v.aux_int = int32_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSR_ACONST, x.type)
        v0.aux_int = int32_to_aux_int(d)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    loop {
        let d = aux_int_to_int32(v.aux_int)
        let x = v_0
        if v_1.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        v.reset(OP_ARMADD_SCONST)
        v.aux_int = int32_to_aux_int(c >> (d as uint64))
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armadd_sshift_r_areg cmd/compile/internal/ssa.rewriteValueARM_OpARMADDSshiftRAreg
function rewrite_value_arm_op_armadd_sshift_r_areg(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        let y = v_2
        v.reset(OP_ARMADD_SCONST)
        v.aux_int = int32_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSRA, x.type)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if v_2.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_2.aux_int)
        if not (0 <= c and c < 32) {
            break
        }
        v.reset(OP_ARMADD_SSHIFT_RA)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armadd_sshift_rl cmd/compile/internal/ssa.rewriteValueARM_OpARMADDSshiftRL
function rewrite_value_arm_op_armadd_sshift_rl(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let d = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        v.reset(OP_ARMADD_SCONST)
        v.aux_int = int32_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSR_LCONST, x.type)
        v0.aux_int = int32_to_aux_int(d)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    loop {
        let d = aux_int_to_int32(v.aux_int)
        let x = v_0
        if v_1.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        v.reset(OP_ARMADD_SCONST)
        v.aux_int = int32_to_aux_int(((c as uint32) >> (d as uint64)) as int32)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armadd_sshift_r_lreg cmd/compile/internal/ssa.rewriteValueARM_OpARMADDSshiftRLreg
function rewrite_value_arm_op_armadd_sshift_r_lreg(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        let y = v_2
        v.reset(OP_ARMADD_SCONST)
        v.aux_int = int32_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSRL, x.type)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if v_2.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_2.aux_int)
        if not (0 <= c and c < 32) {
            break
        }
        v.reset(OP_ARMADD_SSHIFT_RL)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armad_dconst cmd/compile/internal/ssa.rewriteValueARM_OpARMADDconst
function rewrite_value_arm_op_armad_dconst(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_ARMMOV_WADDR {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym = aux_to_sym(v_0.aux)
        let ptr = v_0.args[0]
        v.reset(OP_ARMMOV_WADDR)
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
        let x = v_0
        if not (not is_arm_imm_rot(c as uint32) and is_arm_imm_rot((-c) as uint32)) {
            break
        }
        v.reset(OP_ARMSU_BCONST)
        v.aux_int = int32_to_aux_int(-c)
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        let x = v_0
        if not (buildcfg::goarm.version == 7 and not is_arm_imm_rot(c as uint32) and c as uint32 > 0xffff and (-c) as uint32 <= 0xffff) {
            break
        }
        v.reset(OP_ARMSU_BCONST)
        v.aux_int = int32_to_aux_int(-c)
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let d = aux_int_to_int32(v_0.aux_int)
        v.reset(OP_ARMMOV_WCONST)
        v.aux_int = int32_to_aux_int(c + d)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_ARMAD_DCONST {
            break
        }
        let d = aux_int_to_int32(v_0.aux_int)
        let x = v_0.args[0]
        v.reset(OP_ARMAD_DCONST)
        v.aux_int = int32_to_aux_int(c + d)
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_ARMSU_BCONST {
            break
        }
        let d = aux_int_to_int32(v_0.aux_int)
        let x = v_0.args[0]
        v.reset(OP_ARMAD_DCONST)
        v.aux_int = int32_to_aux_int(c - d)
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_ARMRS_BCONST {
            break
        }
        let d = aux_int_to_int32(v_0.aux_int)
        let x = v_0.args[0]
        v.reset(OP_ARMRS_BCONST)
        v.aux_int = int32_to_aux_int(c + d)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armad_dshift_ll cmd/compile/internal/ssa.rewriteValueARM_OpARMADDshiftLL
function rewrite_value_arm_op_armad_dshift_ll(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let d = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        v.reset(OP_ARMAD_DCONST)
        v.aux_int = int32_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSL_LCONST, x.type)
        v0.aux_int = int32_to_aux_int(d)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    loop {
        let d = aux_int_to_int32(v.aux_int)
        let x = v_0
        if v_1.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        v.reset(OP_ARMAD_DCONST)
        v.aux_int = int32_to_aux_int(c << (d as uint64))
        v.add_arg(x)
        return true
    }
    loop {
        if v.type != typ.u_int16 or aux_int_to_int32(v.aux_int) != 8 or v_0.op != OP_ARMBFXU or v_0.type != typ.u_int16 or aux_int_to_int32(v_0.aux_int) != arm_bf_aux_int(8, 8) as int32 {
            break
        }
        let x = v_0.args[0]
        if x != v_1 {
            break
        }
        v.reset(OP_ARMREV16)
        v.add_arg(x)
        return true
    }
    loop {
        if v.type != typ.u_int16 or aux_int_to_int32(v.aux_int) != 8 or v_0.op != OP_ARMSR_LCONST or v_0.type != typ.u_int16 or aux_int_to_int32(v_0.aux_int) != 24 {
            break
        }
        let v_0_0 = v_0.args[0]
        if v_0_0.op != OP_ARMSL_LCONST or aux_int_to_int32(v_0_0.aux_int) != 16 {
            break
        }
        let x = v_0_0.args[0]
        if x != v_1 or not (buildcfg::goarm.version >= 6) {
            break
        }
        v.reset(OP_ARMREV16)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armad_dshift_l_lreg cmd/compile/internal/ssa.rewriteValueARM_OpARMADDshiftLLreg
function rewrite_value_arm_op_armad_dshift_l_lreg(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        let y = v_2
        v.reset(OP_ARMAD_DCONST)
        v.aux_int = int32_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSLL, x.type)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if v_2.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_2.aux_int)
        if not (0 <= c and c < 32) {
            break
        }
        v.reset(OP_ARMAD_DSHIFT_LL)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armad_dshift_ra cmd/compile/internal/ssa.rewriteValueARM_OpARMADDshiftRA
function rewrite_value_arm_op_armad_dshift_ra(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let d = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        v.reset(OP_ARMAD_DCONST)
        v.aux_int = int32_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSR_ACONST, x.type)
        v0.aux_int = int32_to_aux_int(d)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    loop {
        let d = aux_int_to_int32(v.aux_int)
        let x = v_0
        if v_1.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        v.reset(OP_ARMAD_DCONST)
        v.aux_int = int32_to_aux_int(c >> (d as uint64))
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armad_dshift_r_areg cmd/compile/internal/ssa.rewriteValueARM_OpARMADDshiftRAreg
function rewrite_value_arm_op_armad_dshift_r_areg(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        let y = v_2
        v.reset(OP_ARMAD_DCONST)
        v.aux_int = int32_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSRA, x.type)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if v_2.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_2.aux_int)
        if not (0 <= c and c < 32) {
            break
        }
        v.reset(OP_ARMAD_DSHIFT_RA)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armad_dshift_rl cmd/compile/internal/ssa.rewriteValueARM_OpARMADDshiftRL
function rewrite_value_arm_op_armad_dshift_rl(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let d = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        v.reset(OP_ARMAD_DCONST)
        v.aux_int = int32_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSR_LCONST, x.type)
        v0.aux_int = int32_to_aux_int(d)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    loop {
        let d = aux_int_to_int32(v.aux_int)
        let x = v_0
        if v_1.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        v.reset(OP_ARMAD_DCONST)
        v.aux_int = int32_to_aux_int(((c as uint32) >> (d as uint64)) as int32)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armad_dshift_r_lreg cmd/compile/internal/ssa.rewriteValueARM_OpARMADDshiftRLreg
function rewrite_value_arm_op_armad_dshift_r_lreg(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        let y = v_2
        v.reset(OP_ARMAD_DCONST)
        v.aux_int = int32_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSRL, x.type)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if v_2.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_2.aux_int)
        if not (0 <= c and c < 32) {
            break
        }
        v.reset(OP_ARMAD_DSHIFT_RL)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armand cmd/compile/internal/ssa.rewriteValueARM_OpARMAND
function rewrite_value_arm_op_armand(mutable v: &Value) -> boolean {
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                if v_1.op != OP_ARMMOV_WCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int32(v_1.aux_int)
                v.reset(OP_ARMAN_DCONST)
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
                if v_1.op != OP_ARMSL_LCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int32(v_1.aux_int)
                let y = v_1.args[0]
                v.reset(OP_ARMAN_DSHIFT_LL)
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
                if v_1.op != OP_ARMSR_LCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int32(v_1.aux_int)
                let y = v_1.args[0]
                v.reset(OP_ARMAN_DSHIFT_RL)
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
                if v_1.op != OP_ARMSR_ACONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int32(v_1.aux_int)
                let y = v_1.args[0]
                v.reset(OP_ARMAN_DSHIFT_RA)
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
                if v_1.op != OP_ARMSLL {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let z = v_1.args[1]
                let y = v_1.args[0]
                v.reset(OP_ARMAN_DSHIFT_L_LREG)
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
                let x = v_0
                if v_1.op != OP_ARMSRL {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let z = v_1.args[1]
                let y = v_1.args[0]
                v.reset(OP_ARMAN_DSHIFT_R_LREG)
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
                let x = v_0
                if v_1.op != OP_ARMSRA {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let z = v_1.args[1]
                let y = v_1.args[0]
                v.reset(OP_ARMAN_DSHIFT_R_AREG)
                v.add_arg3(x, y, z)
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
                if v_1.op != OP_ARMMVN {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let y = v_1.args[0]
                v.reset(OP_ARMBIC)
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
                if v_1.op != OP_ARMMV_NSHIFT_LL {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int32(v_1.aux_int)
                let y = v_1.args[0]
                v.reset(OP_ARMBI_CSHIFT_LL)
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
                if v_1.op != OP_ARMMV_NSHIFT_RL {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int32(v_1.aux_int)
                let y = v_1.args[0]
                v.reset(OP_ARMBI_CSHIFT_RL)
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
                if v_1.op != OP_ARMMV_NSHIFT_RA {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int32(v_1.aux_int)
                let y = v_1.args[0]
                v.reset(OP_ARMBI_CSHIFT_RA)
                v.aux_int = int32_to_aux_int(c)
                v.add_arg2(x, y)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    return false
}

//go:linkname rewrite_value_arm_op_arman_dconst cmd/compile/internal/ssa.rewriteValueARM_OpARMANDconst
function rewrite_value_arm_op_arman_dconst(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if aux_int_to_int32(v.aux_int) != 0 {
            break
        }
        v.reset(OP_ARMMOV_WCONST)
        v.aux_int = int32_to_aux_int(0)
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
        let x = v_0
        if not (not is_arm_imm_rot(c as uint32) and is_arm_imm_rot(~(c as uint32))) {
            break
        }
        v.reset(OP_ARMBI_CCONST)
        v.aux_int = int32_to_aux_int((~(c as uint32)) as int32)
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        let x = v_0
        if not (buildcfg::goarm.version == 7 and not is_arm_imm_rot(c as uint32) and c as uint32 > 0xffff and ~(c as uint32) <= 0xffff) {
            break
        }
        v.reset(OP_ARMBI_CCONST)
        v.aux_int = int32_to_aux_int((~(c as uint32)) as int32)
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let d = aux_int_to_int32(v_0.aux_int)
        v.reset(OP_ARMMOV_WCONST)
        v.aux_int = int32_to_aux_int(c & d)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_ARMAN_DCONST {
            break
        }
        let d = aux_int_to_int32(v_0.aux_int)
        let x = v_0.args[0]
        v.reset(OP_ARMAN_DCONST)
        v.aux_int = int32_to_aux_int(c & d)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_arman_dshift_ll cmd/compile/internal/ssa.rewriteValueARM_OpARMANDshiftLL
function rewrite_value_arm_op_arman_dshift_ll(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let d = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        v.reset(OP_ARMAN_DCONST)
        v.aux_int = int32_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSL_LCONST, x.type)
        v0.aux_int = int32_to_aux_int(d)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    loop {
        let d = aux_int_to_int32(v.aux_int)
        let x = v_0
        if v_1.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        v.reset(OP_ARMAN_DCONST)
        v.aux_int = int32_to_aux_int(c << (d as uint64))
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        let y = v_0
        if y.op != OP_ARMSL_LCONST or aux_int_to_int32(y.aux_int) != c {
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

//go:linkname rewrite_value_arm_op_arman_dshift_l_lreg cmd/compile/internal/ssa.rewriteValueARM_OpARMANDshiftLLreg
function rewrite_value_arm_op_arman_dshift_l_lreg(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        let y = v_2
        v.reset(OP_ARMAN_DCONST)
        v.aux_int = int32_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSLL, x.type)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if v_2.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_2.aux_int)
        if not (0 <= c and c < 32) {
            break
        }
        v.reset(OP_ARMAN_DSHIFT_LL)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_arman_dshift_ra cmd/compile/internal/ssa.rewriteValueARM_OpARMANDshiftRA
function rewrite_value_arm_op_arman_dshift_ra(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let d = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        v.reset(OP_ARMAN_DCONST)
        v.aux_int = int32_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSR_ACONST, x.type)
        v0.aux_int = int32_to_aux_int(d)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    loop {
        let d = aux_int_to_int32(v.aux_int)
        let x = v_0
        if v_1.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        v.reset(OP_ARMAN_DCONST)
        v.aux_int = int32_to_aux_int(c >> (d as uint64))
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        let y = v_0
        if y.op != OP_ARMSR_ACONST or aux_int_to_int32(y.aux_int) != c {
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

//go:linkname rewrite_value_arm_op_arman_dshift_r_areg cmd/compile/internal/ssa.rewriteValueARM_OpARMANDshiftRAreg
function rewrite_value_arm_op_arman_dshift_r_areg(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        let y = v_2
        v.reset(OP_ARMAN_DCONST)
        v.aux_int = int32_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSRA, x.type)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if v_2.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_2.aux_int)
        if not (0 <= c and c < 32) {
            break
        }
        v.reset(OP_ARMAN_DSHIFT_RA)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_arman_dshift_rl cmd/compile/internal/ssa.rewriteValueARM_OpARMANDshiftRL
function rewrite_value_arm_op_arman_dshift_rl(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let d = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        v.reset(OP_ARMAN_DCONST)
        v.aux_int = int32_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSR_LCONST, x.type)
        v0.aux_int = int32_to_aux_int(d)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    loop {
        let d = aux_int_to_int32(v.aux_int)
        let x = v_0
        if v_1.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        v.reset(OP_ARMAN_DCONST)
        v.aux_int = int32_to_aux_int(((c as uint32) >> (d as uint64)) as int32)
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        let y = v_0
        if y.op != OP_ARMSR_LCONST or aux_int_to_int32(y.aux_int) != c {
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

//go:linkname rewrite_value_arm_op_arman_dshift_r_lreg cmd/compile/internal/ssa.rewriteValueARM_OpARMANDshiftRLreg
function rewrite_value_arm_op_arman_dshift_r_lreg(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        let y = v_2
        v.reset(OP_ARMAN_DCONST)
        v.aux_int = int32_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSRL, x.type)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if v_2.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_2.aux_int)
        if not (0 <= c and c < 32) {
            break
        }
        v.reset(OP_ARMAN_DSHIFT_RL)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armbfx cmd/compile/internal/ssa.rewriteValueARM_OpARMBFX
function rewrite_value_arm_op_armbfx(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let d = aux_int_to_int32(v_0.aux_int)
        v.reset(OP_ARMMOV_WCONST)
        v.aux_int = int32_to_aux_int((d << (32 - ((c & 0xff) as uint32) - ((c >> 8) as uint32))) >> (32 - ((c >> 8) as uint32)))
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armbfxu cmd/compile/internal/ssa.rewriteValueARM_OpARMBFXU
function rewrite_value_arm_op_armbfxu(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let d = aux_int_to_int32(v_0.aux_int)
        v.reset(OP_ARMMOV_WCONST)
        v.aux_int = int32_to_aux_int((((d as uint32) << (32 - ((c & 0xff) as uint32) - ((c >> 8) as uint32))) >> (32 - ((c >> 8) as uint32))) as int32)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armbic cmd/compile/internal/ssa.rewriteValueARM_OpARMBIC
function rewrite_value_arm_op_armbic(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if v_1.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        v.reset(OP_ARMBI_CCONST)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_ARMSL_LCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        let y = v_1.args[0]
        v.reset(OP_ARMBI_CSHIFT_LL)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_ARMSR_LCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        let y = v_1.args[0]
        v.reset(OP_ARMBI_CSHIFT_RL)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_ARMSR_ACONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        let y = v_1.args[0]
        v.reset(OP_ARMBI_CSHIFT_RA)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_ARMSLL {
            break
        }
        let z = v_1.args[1]
        let y = v_1.args[0]
        v.reset(OP_ARMBI_CSHIFT_L_LREG)
        v.add_arg3(x, y, z)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_ARMSRL {
            break
        }
        let z = v_1.args[1]
        let y = v_1.args[0]
        v.reset(OP_ARMBI_CSHIFT_R_LREG)
        v.add_arg3(x, y, z)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_ARMSRA {
            break
        }
        let z = v_1.args[1]
        let y = v_1.args[0]
        v.reset(OP_ARMBI_CSHIFT_R_AREG)
        v.add_arg3(x, y, z)
        return true
    }
    loop {
        let x = v_0
        if x != v_1 {
            break
        }
        v.reset(OP_ARMMOV_WCONST)
        v.aux_int = int32_to_aux_int(0)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armbi_cconst cmd/compile/internal/ssa.rewriteValueARM_OpARMBICconst
function rewrite_value_arm_op_armbi_cconst(mutable v: &Value) -> boolean {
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
        if not (c as int32 == -1) {
            break
        }
        v.reset(OP_ARMMOV_WCONST)
        v.aux_int = int32_to_aux_int(0)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        let x = v_0
        if not (not is_arm_imm_rot(c as uint32) and is_arm_imm_rot(~(c as uint32))) {
            break
        }
        v.reset(OP_ARMAN_DCONST)
        v.aux_int = int32_to_aux_int((~(c as uint32)) as int32)
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        let x = v_0
        if not (buildcfg::goarm.version == 7 and not is_arm_imm_rot(c as uint32) and c as uint32 > 0xffff and ~(c as uint32) <= 0xffff) {
            break
        }
        v.reset(OP_ARMAN_DCONST)
        v.aux_int = int32_to_aux_int((~(c as uint32)) as int32)
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let d = aux_int_to_int32(v_0.aux_int)
        v.reset(OP_ARMMOV_WCONST)
        v.aux_int = int32_to_aux_int(d & ~c)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_ARMBI_CCONST {
            break
        }
        let d = aux_int_to_int32(v_0.aux_int)
        let x = v_0.args[0]
        v.reset(OP_ARMBI_CCONST)
        v.aux_int = int32_to_aux_int(c | d)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armbi_cshift_ll cmd/compile/internal/ssa.rewriteValueARM_OpARMBICshiftLL
function rewrite_value_arm_op_armbi_cshift_ll(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let d = aux_int_to_int32(v.aux_int)
        let x = v_0
        if v_1.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        v.reset(OP_ARMBI_CCONST)
        v.aux_int = int32_to_aux_int(c << (d as uint64))
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_ARMSL_LCONST or aux_int_to_int32(v_0.aux_int) != c {
            break
        }
        let x = v_0.args[0]
        if x != v_1 {
            break
        }
        v.reset(OP_ARMMOV_WCONST)
        v.aux_int = int32_to_aux_int(0)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armbi_cshift_l_lreg cmd/compile/internal/ssa.rewriteValueARM_OpARMBICshiftLLreg
function rewrite_value_arm_op_armbi_cshift_l_lreg(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        let y = v_1
        if v_2.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_2.aux_int)
        if not (0 <= c and c < 32) {
            break
        }
        v.reset(OP_ARMBI_CSHIFT_LL)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armbi_cshift_ra cmd/compile/internal/ssa.rewriteValueARM_OpARMBICshiftRA
function rewrite_value_arm_op_armbi_cshift_ra(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let d = aux_int_to_int32(v.aux_int)
        let x = v_0
        if v_1.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        v.reset(OP_ARMBI_CCONST)
        v.aux_int = int32_to_aux_int(c >> (d as uint64))
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_ARMSR_ACONST or aux_int_to_int32(v_0.aux_int) != c {
            break
        }
        let x = v_0.args[0]
        if x != v_1 {
            break
        }
        v.reset(OP_ARMMOV_WCONST)
        v.aux_int = int32_to_aux_int(0)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armbi_cshift_r_areg cmd/compile/internal/ssa.rewriteValueARM_OpARMBICshiftRAreg
function rewrite_value_arm_op_armbi_cshift_r_areg(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        let y = v_1
        if v_2.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_2.aux_int)
        if not (0 <= c and c < 32) {
            break
        }
        v.reset(OP_ARMBI_CSHIFT_RA)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armbi_cshift_rl cmd/compile/internal/ssa.rewriteValueARM_OpARMBICshiftRL
function rewrite_value_arm_op_armbi_cshift_rl(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let d = aux_int_to_int32(v.aux_int)
        let x = v_0
        if v_1.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        v.reset(OP_ARMBI_CCONST)
        v.aux_int = int32_to_aux_int(((c as uint32) >> (d as uint64)) as int32)
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_ARMSR_LCONST or aux_int_to_int32(v_0.aux_int) != c {
            break
        }
        let x = v_0.args[0]
        if x != v_1 {
            break
        }
        v.reset(OP_ARMMOV_WCONST)
        v.aux_int = int32_to_aux_int(0)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armbi_cshift_r_lreg cmd/compile/internal/ssa.rewriteValueARM_OpARMBICshiftRLreg
function rewrite_value_arm_op_armbi_cshift_r_lreg(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        let y = v_1
        if v_2.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_2.aux_int)
        if not (0 <= c and c < 32) {
            break
        }
        v.reset(OP_ARMBI_CSHIFT_RL)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armcmn cmd/compile/internal/ssa.rewriteValueARM_OpARMCMN
function rewrite_value_arm_op_armcmn(mutable v: &Value) -> boolean {
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                if v_1.op != OP_ARMMOV_WCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int32(v_1.aux_int)
                v.reset(OP_ARMCM_NCONST)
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
                if v_1.op != OP_ARMSL_LCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int32(v_1.aux_int)
                let y = v_1.args[0]
                v.reset(OP_ARMCM_NSHIFT_LL)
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
                if v_1.op != OP_ARMSR_LCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int32(v_1.aux_int)
                let y = v_1.args[0]
                v.reset(OP_ARMCM_NSHIFT_RL)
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
                if v_1.op != OP_ARMSR_ACONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int32(v_1.aux_int)
                let y = v_1.args[0]
                v.reset(OP_ARMCM_NSHIFT_RA)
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
                if v_1.op != OP_ARMSLL {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let z = v_1.args[1]
                let y = v_1.args[0]
                v.reset(OP_ARMCM_NSHIFT_L_LREG)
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
                let x = v_0
                if v_1.op != OP_ARMSRL {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let z = v_1.args[1]
                let y = v_1.args[0]
                v.reset(OP_ARMCM_NSHIFT_R_LREG)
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
                let x = v_0
                if v_1.op != OP_ARMSRA {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let z = v_1.args[1]
                let y = v_1.args[0]
                v.reset(OP_ARMCM_NSHIFT_R_AREG)
                v.add_arg3(x, y, z)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    return false
}

//go:linkname rewrite_value_arm_op_armcm_nconst cmd/compile/internal/ssa.rewriteValueARM_OpARMCMNconst
function rewrite_value_arm_op_armcm_nconst(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let y = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let x = aux_int_to_int32(v_0.aux_int)
        v.reset(OP_ARM_FLAG_CONSTANT)
        v.aux_int = flag_constant_to_aux_int(add_flags32(x, y))
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armcm_nshift_ll cmd/compile/internal/ssa.rewriteValueARM_OpARMCMNshiftLL
function rewrite_value_arm_op_armcm_nshift_ll(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let d = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        v.reset(OP_ARMCM_NCONST)
        v.aux_int = int32_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSL_LCONST, x.type)
        v0.aux_int = int32_to_aux_int(d)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    loop {
        let d = aux_int_to_int32(v.aux_int)
        let x = v_0
        if v_1.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        v.reset(OP_ARMCM_NCONST)
        v.aux_int = int32_to_aux_int(c << (d as uint64))
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armcm_nshift_l_lreg cmd/compile/internal/ssa.rewriteValueARM_OpARMCMNshiftLLreg
function rewrite_value_arm_op_armcm_nshift_l_lreg(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        let y = v_2
        v.reset(OP_ARMCM_NCONST)
        v.aux_int = int32_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSLL, x.type)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if v_2.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_2.aux_int)
        if not (0 <= c and c < 32) {
            break
        }
        v.reset(OP_ARMCM_NSHIFT_LL)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armcm_nshift_ra cmd/compile/internal/ssa.rewriteValueARM_OpARMCMNshiftRA
function rewrite_value_arm_op_armcm_nshift_ra(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let d = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        v.reset(OP_ARMCM_NCONST)
        v.aux_int = int32_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSR_ACONST, x.type)
        v0.aux_int = int32_to_aux_int(d)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    loop {
        let d = aux_int_to_int32(v.aux_int)
        let x = v_0
        if v_1.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        v.reset(OP_ARMCM_NCONST)
        v.aux_int = int32_to_aux_int(c >> (d as uint64))
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armcm_nshift_r_areg cmd/compile/internal/ssa.rewriteValueARM_OpARMCMNshiftRAreg
function rewrite_value_arm_op_armcm_nshift_r_areg(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        let y = v_2
        v.reset(OP_ARMCM_NCONST)
        v.aux_int = int32_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSRA, x.type)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if v_2.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_2.aux_int)
        if not (0 <= c and c < 32) {
            break
        }
        v.reset(OP_ARMCM_NSHIFT_RA)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armcm_nshift_rl cmd/compile/internal/ssa.rewriteValueARM_OpARMCMNshiftRL
function rewrite_value_arm_op_armcm_nshift_rl(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let d = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        v.reset(OP_ARMCM_NCONST)
        v.aux_int = int32_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSR_LCONST, x.type)
        v0.aux_int = int32_to_aux_int(d)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    loop {
        let d = aux_int_to_int32(v.aux_int)
        let x = v_0
        if v_1.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        v.reset(OP_ARMCM_NCONST)
        v.aux_int = int32_to_aux_int(((c as uint32) >> (d as uint64)) as int32)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armcm_nshift_r_lreg cmd/compile/internal/ssa.rewriteValueARM_OpARMCMNshiftRLreg
function rewrite_value_arm_op_armcm_nshift_r_lreg(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        let y = v_2
        v.reset(OP_ARMCM_NCONST)
        v.aux_int = int32_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSRL, x.type)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if v_2.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_2.aux_int)
        if not (0 <= c and c < 32) {
            break
        }
        v.reset(OP_ARMCM_NSHIFT_RL)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armcmovwh_sconst cmd/compile/internal/ssa.rewriteValueARM_OpARMCMOVWHSconst
function rewrite_value_arm_op_armcmovwh_sconst(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_1.op != OP_ARM_FLAG_CONSTANT {
            break
        }
        let fc = aux_int_to_flag_constant(v_1.aux_int)
        if not fc.uge() {
            break
        }
        v.reset(OP_ARMMOV_WCONST)
        v.aux_int = int32_to_aux_int(c)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_ARM_FLAG_CONSTANT {
            break
        }
        let fc = aux_int_to_flag_constant(v_1.aux_int)
        if not fc.ult() {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        let x = v_0
        if v_1.op != OP_ARM_INVERT_FLAGS {
            break
        }
        let flags = v_1.args[0]
        v.reset(OP_ARMCMOVWL_SCONST)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg2(x, flags)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armcmovwl_sconst cmd/compile/internal/ssa.rewriteValueARM_OpARMCMOVWLSconst
function rewrite_value_arm_op_armcmovwl_sconst(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_1.op != OP_ARM_FLAG_CONSTANT {
            break
        }
        let fc = aux_int_to_flag_constant(v_1.aux_int)
        if not fc.ule() {
            break
        }
        v.reset(OP_ARMMOV_WCONST)
        v.aux_int = int32_to_aux_int(c)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_ARM_FLAG_CONSTANT {
            break
        }
        let fc = aux_int_to_flag_constant(v_1.aux_int)
        if not fc.ugt() {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        let x = v_0
        if v_1.op != OP_ARM_INVERT_FLAGS {
            break
        }
        let flags = v_1.args[0]
        v.reset(OP_ARMCMOVWH_SCONST)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg2(x, flags)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armcmp cmd/compile/internal/ssa.rewriteValueARM_OpARMCMP
function rewrite_value_arm_op_armcmp(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        if v_1.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        v.reset(OP_ARMCM_PCONST)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        v.reset(OP_ARM_INVERT_FLAGS)
        let mutable v0 = b.new_value0(v.pos, OP_ARMCM_PCONST, types::type_flags)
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
        v.reset(OP_ARM_INVERT_FLAGS)
        let mutable v0 = b.new_value0(v.pos, OP_ARMCMP, types::type_flags)
        v0.add_arg2(y, x)
        v.add_arg(v0)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_ARMSL_LCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        let y = v_1.args[0]
        v.reset(OP_ARMCM_PSHIFT_LL)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg2(x, y)
        return true
    }
    loop {
        if v_0.op != OP_ARMSL_LCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let y = v_0.args[0]
        let x = v_1
        v.reset(OP_ARM_INVERT_FLAGS)
        let mutable v0 = b.new_value0(v.pos, OP_ARMCM_PSHIFT_LL, types::type_flags)
        v0.aux_int = int32_to_aux_int(c)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_ARMSR_LCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        let y = v_1.args[0]
        v.reset(OP_ARMCM_PSHIFT_RL)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg2(x, y)
        return true
    }
    loop {
        if v_0.op != OP_ARMSR_LCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let y = v_0.args[0]
        let x = v_1
        v.reset(OP_ARM_INVERT_FLAGS)
        let mutable v0 = b.new_value0(v.pos, OP_ARMCM_PSHIFT_RL, types::type_flags)
        v0.aux_int = int32_to_aux_int(c)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_ARMSR_ACONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        let y = v_1.args[0]
        v.reset(OP_ARMCM_PSHIFT_RA)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg2(x, y)
        return true
    }
    loop {
        if v_0.op != OP_ARMSR_ACONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let y = v_0.args[0]
        let x = v_1
        v.reset(OP_ARM_INVERT_FLAGS)
        let mutable v0 = b.new_value0(v.pos, OP_ARMCM_PSHIFT_RA, types::type_flags)
        v0.aux_int = int32_to_aux_int(c)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_ARMSLL {
            break
        }
        let z = v_1.args[1]
        let y = v_1.args[0]
        v.reset(OP_ARMCM_PSHIFT_L_LREG)
        v.add_arg3(x, y, z)
        return true
    }
    loop {
        if v_0.op != OP_ARMSLL {
            break
        }
        let z = v_0.args[1]
        let y = v_0.args[0]
        let x = v_1
        v.reset(OP_ARM_INVERT_FLAGS)
        let mutable v0 = b.new_value0(v.pos, OP_ARMCM_PSHIFT_L_LREG, types::type_flags)
        v0.add_arg3(x, y, z)
        v.add_arg(v0)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_ARMSRL {
            break
        }
        let z = v_1.args[1]
        let y = v_1.args[0]
        v.reset(OP_ARMCM_PSHIFT_R_LREG)
        v.add_arg3(x, y, z)
        return true
    }
    loop {
        if v_0.op != OP_ARMSRL {
            break
        }
        let z = v_0.args[1]
        let y = v_0.args[0]
        let x = v_1
        v.reset(OP_ARM_INVERT_FLAGS)
        let mutable v0 = b.new_value0(v.pos, OP_ARMCM_PSHIFT_R_LREG, types::type_flags)
        v0.add_arg3(x, y, z)
        v.add_arg(v0)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_ARMSRA {
            break
        }
        let z = v_1.args[1]
        let y = v_1.args[0]
        v.reset(OP_ARMCM_PSHIFT_R_AREG)
        v.add_arg3(x, y, z)
        return true
    }
    loop {
        if v_0.op != OP_ARMSRA {
            break
        }
        let z = v_0.args[1]
        let y = v_0.args[0]
        let x = v_1
        v.reset(OP_ARM_INVERT_FLAGS)
        let mutable v0 = b.new_value0(v.pos, OP_ARMCM_PSHIFT_R_AREG, types::type_flags)
        v0.add_arg3(x, y, z)
        v.add_arg(v0)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armcmpd cmd/compile/internal/ssa.rewriteValueARM_OpARMCMPD
function rewrite_value_arm_op_armcmpd(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if v_1.op != OP_ARMMOV_DCONST or aux_int_to_float64(v_1.aux_int) != 0 {
            break
        }
        v.reset(OP_ARMCMPD0)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armcmpf cmd/compile/internal/ssa.rewriteValueARM_OpARMCMPF
function rewrite_value_arm_op_armcmpf(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if v_1.op != OP_ARMMOV_FCONST or aux_int_to_float64(v_1.aux_int) != 0 {
            break
        }
        v.reset(OP_ARMCMPF0)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armcm_pconst cmd/compile/internal/ssa.rewriteValueARM_OpARMCMPconst
function rewrite_value_arm_op_armcm_pconst(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let y = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let x = aux_int_to_int32(v_0.aux_int)
        v.reset(OP_ARM_FLAG_CONSTANT)
        v.aux_int = flag_constant_to_aux_int(sub_flags32(x, y))
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_ARMMOVB_UREG or not (0xff < c) {
            break
        }
        v.reset(OP_ARM_FLAG_CONSTANT)
        v.aux_int = flag_constant_to_aux_int(sub_flags32(0, 1))
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_ARMMOVH_UREG or not (0xffff < c) {
            break
        }
        v.reset(OP_ARM_FLAG_CONSTANT)
        v.aux_int = flag_constant_to_aux_int(sub_flags32(0, 1))
        return true
    }
    loop {
        let n = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_ARMAN_DCONST {
            break
        }
        let m = aux_int_to_int32(v_0.aux_int)
        if not (0 <= m and m < n) {
            break
        }
        v.reset(OP_ARM_FLAG_CONSTANT)
        v.aux_int = flag_constant_to_aux_int(sub_flags32(0, 1))
        return true
    }
    loop {
        let n = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_ARMSR_LCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        if not (0 <= n and 0 < c and c <= 32 and 1 << ((32 - c) as uint32) <= n as uint32) {
            break
        }
        v.reset(OP_ARM_FLAG_CONSTANT)
        v.aux_int = flag_constant_to_aux_int(sub_flags32(0, 1))
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armcm_pshift_ll cmd/compile/internal/ssa.rewriteValueARM_OpARMCMPshiftLL
function rewrite_value_arm_op_armcm_pshift_ll(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let d = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        v.reset(OP_ARM_INVERT_FLAGS)
        let mutable v0 = b.new_value0(v.pos, OP_ARMCM_PCONST, types::type_flags)
        v0.aux_int = int32_to_aux_int(c)
        let mutable v1 = b.new_value0(v.pos, OP_ARMSL_LCONST, x.type)
        v1.aux_int = int32_to_aux_int(d)
        v1.add_arg(x)
        v0.add_arg(v1)
        v.add_arg(v0)
        return true
    }
    loop {
        let d = aux_int_to_int32(v.aux_int)
        let x = v_0
        if v_1.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        v.reset(OP_ARMCM_PCONST)
        v.aux_int = int32_to_aux_int(c << (d as uint64))
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armcm_pshift_l_lreg cmd/compile/internal/ssa.rewriteValueARM_OpARMCMPshiftLLreg
function rewrite_value_arm_op_armcm_pshift_l_lreg(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        let y = v_2
        v.reset(OP_ARM_INVERT_FLAGS)
        let mutable v0 = b.new_value0(v.pos, OP_ARMCM_PCONST, types::type_flags)
        v0.aux_int = int32_to_aux_int(c)
        let mutable v1 = b.new_value0(v.pos, OP_ARMSLL, x.type)
        v1.add_arg2(x, y)
        v0.add_arg(v1)
        v.add_arg(v0)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if v_2.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_2.aux_int)
        if not (0 <= c and c < 32) {
            break
        }
        v.reset(OP_ARMCM_PSHIFT_LL)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armcm_pshift_ra cmd/compile/internal/ssa.rewriteValueARM_OpARMCMPshiftRA
function rewrite_value_arm_op_armcm_pshift_ra(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let d = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        v.reset(OP_ARM_INVERT_FLAGS)
        let mutable v0 = b.new_value0(v.pos, OP_ARMCM_PCONST, types::type_flags)
        v0.aux_int = int32_to_aux_int(c)
        let mutable v1 = b.new_value0(v.pos, OP_ARMSR_ACONST, x.type)
        v1.aux_int = int32_to_aux_int(d)
        v1.add_arg(x)
        v0.add_arg(v1)
        v.add_arg(v0)
        return true
    }
    loop {
        let d = aux_int_to_int32(v.aux_int)
        let x = v_0
        if v_1.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        v.reset(OP_ARMCM_PCONST)
        v.aux_int = int32_to_aux_int(c >> (d as uint64))
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armcm_pshift_r_areg cmd/compile/internal/ssa.rewriteValueARM_OpARMCMPshiftRAreg
function rewrite_value_arm_op_armcm_pshift_r_areg(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        let y = v_2
        v.reset(OP_ARM_INVERT_FLAGS)
        let mutable v0 = b.new_value0(v.pos, OP_ARMCM_PCONST, types::type_flags)
        v0.aux_int = int32_to_aux_int(c)
        let mutable v1 = b.new_value0(v.pos, OP_ARMSRA, x.type)
        v1.add_arg2(x, y)
        v0.add_arg(v1)
        v.add_arg(v0)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if v_2.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_2.aux_int)
        if not (0 <= c and c < 32) {
            break
        }
        v.reset(OP_ARMCM_PSHIFT_RA)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armcm_pshift_rl cmd/compile/internal/ssa.rewriteValueARM_OpARMCMPshiftRL
function rewrite_value_arm_op_armcm_pshift_rl(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let d = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        v.reset(OP_ARM_INVERT_FLAGS)
        let mutable v0 = b.new_value0(v.pos, OP_ARMCM_PCONST, types::type_flags)
        v0.aux_int = int32_to_aux_int(c)
        let mutable v1 = b.new_value0(v.pos, OP_ARMSR_LCONST, x.type)
        v1.aux_int = int32_to_aux_int(d)
        v1.add_arg(x)
        v0.add_arg(v1)
        v.add_arg(v0)
        return true
    }
    loop {
        let d = aux_int_to_int32(v.aux_int)
        let x = v_0
        if v_1.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        v.reset(OP_ARMCM_PCONST)
        v.aux_int = int32_to_aux_int(((c as uint32) >> (d as uint64)) as int32)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armcm_pshift_r_lreg cmd/compile/internal/ssa.rewriteValueARM_OpARMCMPshiftRLreg
function rewrite_value_arm_op_armcm_pshift_r_lreg(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        let y = v_2
        v.reset(OP_ARM_INVERT_FLAGS)
        let mutable v0 = b.new_value0(v.pos, OP_ARMCM_PCONST, types::type_flags)
        v0.aux_int = int32_to_aux_int(c)
        let mutable v1 = b.new_value0(v.pos, OP_ARMSRL, x.type)
        v1.add_arg2(x, y)
        v0.add_arg(v1)
        v.add_arg(v0)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if v_2.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_2.aux_int)
        if not (0 <= c and c < 32) {
            break
        }
        v.reset(OP_ARMCM_PSHIFT_RL)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_arm_equal cmd/compile/internal/ssa.rewriteValueARM_OpARMEqual
function rewrite_value_arm_op_arm_equal(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP_ARM_FLAG_CONSTANT {
            break
        }
        let fc = aux_int_to_flag_constant(v_0.aux_int)
        v.reset(OP_ARMMOV_WCONST)
        v.aux_int = int32_to_aux_int(b2i32(fc.eq()))
        return true
    }
    loop {
        if v_0.op != OP_ARM_INVERT_FLAGS {
            break
        }
        let x = v_0.args[0]
        v.reset(OP_ARM_EQUAL)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_arm_greater_equal cmd/compile/internal/ssa.rewriteValueARM_OpARMGreaterEqual
function rewrite_value_arm_op_arm_greater_equal(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP_ARM_FLAG_CONSTANT {
            break
        }
        let fc = aux_int_to_flag_constant(v_0.aux_int)
        v.reset(OP_ARMMOV_WCONST)
        v.aux_int = int32_to_aux_int(b2i32(fc.ge()))
        return true
    }
    loop {
        if v_0.op != OP_ARM_INVERT_FLAGS {
            break
        }
        let x = v_0.args[0]
        v.reset(OP_ARM_LESS_EQUAL)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_arm_greater_equal_u cmd/compile/internal/ssa.rewriteValueARM_OpARMGreaterEqualU
function rewrite_value_arm_op_arm_greater_equal_u(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP_ARM_FLAG_CONSTANT {
            break
        }
        let fc = aux_int_to_flag_constant(v_0.aux_int)
        v.reset(OP_ARMMOV_WCONST)
        v.aux_int = int32_to_aux_int(b2i32(fc.uge()))
        return true
    }
    loop {
        if v_0.op != OP_ARM_INVERT_FLAGS {
            break
        }
        let x = v_0.args[0]
        v.reset(OP_ARM_LESS_EQUAL_U)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_arm_greater_than cmd/compile/internal/ssa.rewriteValueARM_OpARMGreaterThan
function rewrite_value_arm_op_arm_greater_than(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP_ARM_FLAG_CONSTANT {
            break
        }
        let fc = aux_int_to_flag_constant(v_0.aux_int)
        v.reset(OP_ARMMOV_WCONST)
        v.aux_int = int32_to_aux_int(b2i32(fc.gt()))
        return true
    }
    loop {
        if v_0.op != OP_ARM_INVERT_FLAGS {
            break
        }
        let x = v_0.args[0]
        v.reset(OP_ARM_LESS_THAN)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_arm_greater_than_u cmd/compile/internal/ssa.rewriteValueARM_OpARMGreaterThanU
function rewrite_value_arm_op_arm_greater_than_u(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP_ARM_FLAG_CONSTANT {
            break
        }
        let fc = aux_int_to_flag_constant(v_0.aux_int)
        v.reset(OP_ARMMOV_WCONST)
        v.aux_int = int32_to_aux_int(b2i32(fc.ugt()))
        return true
    }
    loop {
        if v_0.op != OP_ARM_INVERT_FLAGS {
            break
        }
        let x = v_0.args[0]
        v.reset(OP_ARM_LESS_THAN_U)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_arm_less_equal cmd/compile/internal/ssa.rewriteValueARM_OpARMLessEqual
function rewrite_value_arm_op_arm_less_equal(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP_ARM_FLAG_CONSTANT {
            break
        }
        let fc = aux_int_to_flag_constant(v_0.aux_int)
        v.reset(OP_ARMMOV_WCONST)
        v.aux_int = int32_to_aux_int(b2i32(fc.le()))
        return true
    }
    loop {
        if v_0.op != OP_ARM_INVERT_FLAGS {
            break
        }
        let x = v_0.args[0]
        v.reset(OP_ARM_GREATER_EQUAL)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_arm_less_equal_u cmd/compile/internal/ssa.rewriteValueARM_OpARMLessEqualU
function rewrite_value_arm_op_arm_less_equal_u(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP_ARM_FLAG_CONSTANT {
            break
        }
        let fc = aux_int_to_flag_constant(v_0.aux_int)
        v.reset(OP_ARMMOV_WCONST)
        v.aux_int = int32_to_aux_int(b2i32(fc.ule()))
        return true
    }
    loop {
        if v_0.op != OP_ARM_INVERT_FLAGS {
            break
        }
        let x = v_0.args[0]
        v.reset(OP_ARM_GREATER_EQUAL_U)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_arm_less_than cmd/compile/internal/ssa.rewriteValueARM_OpARMLessThan
function rewrite_value_arm_op_arm_less_than(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP_ARM_FLAG_CONSTANT {
            break
        }
        let fc = aux_int_to_flag_constant(v_0.aux_int)
        v.reset(OP_ARMMOV_WCONST)
        v.aux_int = int32_to_aux_int(b2i32(fc.lt()))
        return true
    }
    loop {
        if v_0.op != OP_ARM_INVERT_FLAGS {
            break
        }
        let x = v_0.args[0]
        v.reset(OP_ARM_GREATER_THAN)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_arm_less_than_u cmd/compile/internal/ssa.rewriteValueARM_OpARMLessThanU
function rewrite_value_arm_op_arm_less_than_u(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP_ARM_FLAG_CONSTANT {
            break
        }
        let fc = aux_int_to_flag_constant(v_0.aux_int)
        v.reset(OP_ARMMOV_WCONST)
        v.aux_int = int32_to_aux_int(b2i32(fc.ult()))
        return true
    }
    loop {
        if v_0.op != OP_ARM_INVERT_FLAGS {
            break
        }
        let x = v_0.args[0]
        v.reset(OP_ARM_GREATER_THAN_U)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_arm_lowered_panic_bounds_rc cmd/compile/internal/ssa.rewriteValueARM_OpARMLoweredPanicBoundsRC
function rewrite_value_arm_op_arm_lowered_panic_bounds_rc(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let kind = aux_int_to_int64(v.aux_int)
        let p = aux_to_panic_bounds_c(v.aux)
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let mem = v_1
        v.reset(OP_ARM_LOWERED_PANIC_BOUNDS_CC)
        v.aux_int = int64_to_aux_int(kind)
        v.aux = panic_bounds_cc_to_aux(PanicBoundsCC { cx: c as int64, cy: p.c })
        v.add_arg(mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_arm_lowered_panic_bounds_rr cmd/compile/internal/ssa.rewriteValueARM_OpARMLoweredPanicBoundsRR
function rewrite_value_arm_op_arm_lowered_panic_bounds_rr(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let kind = aux_int_to_int64(v.aux_int)
        let x = v_0
        if v_1.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        let mem = v_2
        v.reset(OP_ARM_LOWERED_PANIC_BOUNDS_RC)
        v.aux_int = int64_to_aux_int(kind)
        v.aux = panic_bounds_c_to_aux(PanicBoundsC { c: c as int64 })
        v.add_arg2(x, mem)
        return true
    }
    loop {
        let kind = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let y = v_1
        let mem = v_2
        v.reset(OP_ARM_LOWERED_PANIC_BOUNDS_CR)
        v.aux_int = int64_to_aux_int(kind)
        v.aux = panic_bounds_c_to_aux(PanicBoundsC { c: c as int64 })
        v.add_arg2(y, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_arm_lowered_panic_extend_rc cmd/compile/internal/ssa.rewriteValueARM_OpARMLoweredPanicExtendRC
function rewrite_value_arm_op_arm_lowered_panic_extend_rc(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let kind = aux_int_to_int64(v.aux_int)
        let p = aux_to_panic_bounds_c(v.aux)
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let hi = aux_int_to_int32(v_0.aux_int)
        if v_1.op != OP_ARMMOV_WCONST {
            break
        }
        let lo = aux_int_to_int32(v_1.aux_int)
        let mem = v_2
        v.reset(OP_ARM_LOWERED_PANIC_BOUNDS_CC)
        v.aux_int = int64_to_aux_int(kind)
        v.aux = panic_bounds_cc_to_aux(PanicBoundsCC { cx: ((hi as int64) << 32) + (lo as uint32 as int64), cy: p.c })
        v.add_arg(mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_arm_lowered_panic_extend_rr cmd/compile/internal/ssa.rewriteValueARM_OpARMLoweredPanicExtendRR
function rewrite_value_arm_op_arm_lowered_panic_extend_rr(mutable v: &Value) -> boolean {
    let v_3 = v.args[3]
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let kind = aux_int_to_int64(v.aux_int)
        let hi = v_0
        let lo = v_1
        if v_2.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_2.aux_int)
        let mem = v_3
        v.reset(OP_ARM_LOWERED_PANIC_EXTEND_RC)
        v.aux_int = int64_to_aux_int(kind)
        v.aux = panic_bounds_c_to_aux(PanicBoundsC { c: c as int64 })
        v.add_arg3(hi, lo, mem)
        return true
    }
    loop {
        let kind = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let hi = aux_int_to_int32(v_0.aux_int)
        if v_1.op != OP_ARMMOV_WCONST {
            break
        }
        let lo = aux_int_to_int32(v_1.aux_int)
        let y = v_2
        let mem = v_3
        v.reset(OP_ARM_LOWERED_PANIC_BOUNDS_CR)
        v.aux_int = int64_to_aux_int(kind)
        v.aux = panic_bounds_c_to_aux(PanicBoundsC { c: ((hi as int64) << 32) + (lo as uint32 as int64) })
        v.add_arg2(y, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armmovb_uload cmd/compile/internal/ssa.rewriteValueARM_OpARMMOVBUload
function rewrite_value_arm_op_armmovb_uload(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_ARMAD_DCONST {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let ptr = v_0.args[0]
        let mem = v_1
        v.reset(OP_ARMMOVB_ULOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(sym)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_ARMSU_BCONST {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let ptr = v_0.args[0]
        let mem = v_1
        v.reset(OP_ARMMOVB_ULOAD)
        v.aux_int = int32_to_aux_int(off1 - off2)
        v.aux = sym_to_aux(sym)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP_ARMMOV_WADDR {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let ptr = v_0.args[0]
        let mem = v_1
        if not can_merge_sym(sym1, sym2) {
            break
        }
        v.reset(OP_ARMMOVB_ULOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_ARMMOV_BSTORE {
            break
        }
        let off2 = aux_int_to_int32(v_1.aux_int)
        let sym2 = aux_to_sym(v_1.aux)
        let x = v_1.args[1]
        let ptr2 = v_1.args[0]
        if not (sym == sym2 and off == off2 and is_same_ptr(ptr, ptr2)) {
            break
        }
        v.reset(OP_ARMMOVB_UREG)
        v.add_arg(x)
        return true
    }
    loop {
        if aux_int_to_int32(v.aux_int) != 0 {
            break
        }
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_ARMADD {
            break
        }
        let idx = v_0.args[1]
        let ptr = v_0.args[0]
        let mem = v_1
        if not (sym == nil) {
            break
        }
        v.reset(OP_ARMMOVB_ULOADIDX)
        v.add_arg3(ptr, idx, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_SB or not sym_is_ro(sym) {
            break
        }
        v.reset(OP_ARMMOV_WCONST)
        v.aux_int = int32_to_aux_int(read8(sym, off as int64) as int32)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armmovb_uloadidx cmd/compile/internal/ssa.rewriteValueARM_OpARMMOVBUloadidx
function rewrite_value_arm_op_armmovb_uloadidx(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let ptr = v_0
        let idx = v_1
        if v_2.op != OP_ARMMOV_BSTOREIDX {
            break
        }
        let x = v_2.args[2]
        let ptr2 = v_2.args[0]
        if idx != v_2.args[1] or not is_same_ptr(ptr, ptr2) {
            break
        }
        v.reset(OP_ARMMOVB_UREG)
        v.add_arg(x)
        return true
    }
    loop {
        let ptr = v_0
        if v_1.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        let mem = v_2
        v.reset(OP_ARMMOVB_ULOAD)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let ptr = v_1
        let mem = v_2
        v.reset(OP_ARMMOVB_ULOAD)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg2(ptr, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armmovb_ureg cmd/compile/internal/ssa.rewriteValueARM_OpARMMOVBUreg
function rewrite_value_arm_op_armmovb_ureg(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if x.op != OP_ARMMOVB_ULOAD {
            break
        }
        v.reset(OP_ARMMOV_WREG)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_ARMAN_DCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_0.args[0]
        v.reset(OP_ARMAN_DCONST)
        v.aux_int = int32_to_aux_int(c & 0xff)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_ARMMOVB_UREG {
            break
        }
        v.reset(OP_ARMMOV_WREG)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        v.reset(OP_ARMMOV_WCONST)
        v.aux_int = int32_to_aux_int(c as uint8 as int32)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armmov_bload cmd/compile/internal/ssa.rewriteValueARM_OpARMMOVBload
function rewrite_value_arm_op_armmov_bload(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_ARMAD_DCONST {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let ptr = v_0.args[0]
        let mem = v_1
        v.reset(OP_ARMMOV_BLOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(sym)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_ARMSU_BCONST {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let ptr = v_0.args[0]
        let mem = v_1
        v.reset(OP_ARMMOV_BLOAD)
        v.aux_int = int32_to_aux_int(off1 - off2)
        v.aux = sym_to_aux(sym)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP_ARMMOV_WADDR {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let ptr = v_0.args[0]
        let mem = v_1
        if not can_merge_sym(sym1, sym2) {
            break
        }
        v.reset(OP_ARMMOV_BLOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_ARMMOV_BSTORE {
            break
        }
        let off2 = aux_int_to_int32(v_1.aux_int)
        let sym2 = aux_to_sym(v_1.aux)
        let x = v_1.args[1]
        let ptr2 = v_1.args[0]
        if not (sym == sym2 and off == off2 and is_same_ptr(ptr, ptr2)) {
            break
        }
        v.reset(OP_ARMMOV_BREG)
        v.add_arg(x)
        return true
    }
    loop {
        if aux_int_to_int32(v.aux_int) != 0 {
            break
        }
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_ARMADD {
            break
        }
        let idx = v_0.args[1]
        let ptr = v_0.args[0]
        let mem = v_1
        if not (sym == nil) {
            break
        }
        v.reset(OP_ARMMOV_BLOADIDX)
        v.add_arg3(ptr, idx, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_SB or not sym_is_ro(sym) {
            break
        }
        v.reset(OP_ARMMOV_WCONST)
        v.aux_int = int32_to_aux_int(read8(sym, off as int64) as int8 as int32)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armmov_bloadidx cmd/compile/internal/ssa.rewriteValueARM_OpARMMOVBloadidx
function rewrite_value_arm_op_armmov_bloadidx(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let ptr = v_0
        let idx = v_1
        if v_2.op != OP_ARMMOV_BSTOREIDX {
            break
        }
        let x = v_2.args[2]
        let ptr2 = v_2.args[0]
        if idx != v_2.args[1] or not is_same_ptr(ptr, ptr2) {
            break
        }
        v.reset(OP_ARMMOV_BREG)
        v.add_arg(x)
        return true
    }
    loop {
        let ptr = v_0
        if v_1.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        let mem = v_2
        v.reset(OP_ARMMOV_BLOAD)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let ptr = v_1
        let mem = v_2
        v.reset(OP_ARMMOV_BLOAD)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg2(ptr, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armmov_breg cmd/compile/internal/ssa.rewriteValueARM_OpARMMOVBreg
function rewrite_value_arm_op_armmov_breg(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if x.op != OP_ARMMOV_BLOAD {
            break
        }
        v.reset(OP_ARMMOV_WREG)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_ARMAN_DCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_0.args[0]
        if not (c & 0x80 == 0) {
            break
        }
        v.reset(OP_ARMAN_DCONST)
        v.aux_int = int32_to_aux_int(c & 0x7f)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_ARMMOV_BREG {
            break
        }
        v.reset(OP_ARMMOV_WREG)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        v.reset(OP_ARMMOV_WCONST)
        v.aux_int = int32_to_aux_int(c as int8 as int32)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armmov_bstore cmd/compile/internal/ssa.rewriteValueARM_OpARMMOVBstore
function rewrite_value_arm_op_armmov_bstore(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_ARMAD_DCONST {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let ptr = v_0.args[0]
        let val = v_1
        let mem = v_2
        v.reset(OP_ARMMOV_BSTORE)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, val, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_ARMSU_BCONST {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let ptr = v_0.args[0]
        let val = v_1
        let mem = v_2
        v.reset(OP_ARMMOV_BSTORE)
        v.aux_int = int32_to_aux_int(off1 - off2)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, val, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP_ARMMOV_WADDR {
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
        v.reset(OP_ARMMOV_BSTORE)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg3(ptr, val, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_ARMMOV_BREG {
            break
        }
        let x = v_1.args[0]
        let mem = v_2
        v.reset(OP_ARMMOV_BSTORE)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, x, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_ARMMOVB_UREG {
            break
        }
        let x = v_1.args[0]
        let mem = v_2
        v.reset(OP_ARMMOV_BSTORE)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, x, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_ARMMOV_HREG {
            break
        }
        let x = v_1.args[0]
        let mem = v_2
        v.reset(OP_ARMMOV_BSTORE)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, x, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_ARMMOVH_UREG {
            break
        }
        let x = v_1.args[0]
        let mem = v_2
        v.reset(OP_ARMMOV_BSTORE)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, x, mem)
        return true
    }
    loop {
        if aux_int_to_int32(v.aux_int) != 0 {
            break
        }
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_ARMADD {
            break
        }
        let idx = v_0.args[1]
        let ptr = v_0.args[0]
        let val = v_1
        let mem = v_2
        if not (sym == nil) {
            break
        }
        v.reset(OP_ARMMOV_BSTOREIDX)
        v.add_arg4(ptr, idx, val, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armmov_bstoreidx cmd/compile/internal/ssa.rewriteValueARM_OpARMMOVBstoreidx
function rewrite_value_arm_op_armmov_bstoreidx(mutable v: &Value) -> boolean {
    let v_3 = v.args[3]
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let ptr = v_0
        if v_1.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        let val = v_2
        let mem = v_3
        v.reset(OP_ARMMOV_BSTORE)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg3(ptr, val, mem)
        return true
    }
    loop {
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let ptr = v_1
        let val = v_2
        let mem = v_3
        v.reset(OP_ARMMOV_BSTORE)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg3(ptr, val, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armmov_dload cmd/compile/internal/ssa.rewriteValueARM_OpARMMOVDload
function rewrite_value_arm_op_armmov_dload(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_ARMAD_DCONST {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let ptr = v_0.args[0]
        let mem = v_1
        v.reset(OP_ARMMOV_DLOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(sym)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_ARMSU_BCONST {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let ptr = v_0.args[0]
        let mem = v_1
        v.reset(OP_ARMMOV_DLOAD)
        v.aux_int = int32_to_aux_int(off1 - off2)
        v.aux = sym_to_aux(sym)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP_ARMMOV_WADDR {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let ptr = v_0.args[0]
        let mem = v_1
        if not can_merge_sym(sym1, sym2) {
            break
        }
        v.reset(OP_ARMMOV_DLOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_ARMMOV_DSTORE {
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

//go:linkname rewrite_value_arm_op_armmov_dstore cmd/compile/internal/ssa.rewriteValueARM_OpARMMOVDstore
function rewrite_value_arm_op_armmov_dstore(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_ARMAD_DCONST {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let ptr = v_0.args[0]
        let val = v_1
        let mem = v_2
        v.reset(OP_ARMMOV_DSTORE)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, val, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_ARMSU_BCONST {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let ptr = v_0.args[0]
        let val = v_1
        let mem = v_2
        v.reset(OP_ARMMOV_DSTORE)
        v.aux_int = int32_to_aux_int(off1 - off2)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, val, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP_ARMMOV_WADDR {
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
        v.reset(OP_ARMMOV_DSTORE)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg3(ptr, val, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armmov_fload cmd/compile/internal/ssa.rewriteValueARM_OpARMMOVFload
function rewrite_value_arm_op_armmov_fload(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_ARMAD_DCONST {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let ptr = v_0.args[0]
        let mem = v_1
        v.reset(OP_ARMMOV_FLOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(sym)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_ARMSU_BCONST {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let ptr = v_0.args[0]
        let mem = v_1
        v.reset(OP_ARMMOV_FLOAD)
        v.aux_int = int32_to_aux_int(off1 - off2)
        v.aux = sym_to_aux(sym)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP_ARMMOV_WADDR {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let ptr = v_0.args[0]
        let mem = v_1
        if not can_merge_sym(sym1, sym2) {
            break
        }
        v.reset(OP_ARMMOV_FLOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_ARMMOV_FSTORE {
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

//go:linkname rewrite_value_arm_op_armmov_fstore cmd/compile/internal/ssa.rewriteValueARM_OpARMMOVFstore
function rewrite_value_arm_op_armmov_fstore(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_ARMAD_DCONST {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let ptr = v_0.args[0]
        let val = v_1
        let mem = v_2
        v.reset(OP_ARMMOV_FSTORE)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, val, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_ARMSU_BCONST {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let ptr = v_0.args[0]
        let val = v_1
        let mem = v_2
        v.reset(OP_ARMMOV_FSTORE)
        v.aux_int = int32_to_aux_int(off1 - off2)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, val, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP_ARMMOV_WADDR {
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
        v.reset(OP_ARMMOV_FSTORE)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg3(ptr, val, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armmovh_uload cmd/compile/internal/ssa.rewriteValueARM_OpARMMOVHUload
function rewrite_value_arm_op_armmovh_uload(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let b = v.block
    let config = b.func.config
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_ARMAD_DCONST {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let ptr = v_0.args[0]
        let mem = v_1
        v.reset(OP_ARMMOVH_ULOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(sym)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_ARMSU_BCONST {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let ptr = v_0.args[0]
        let mem = v_1
        v.reset(OP_ARMMOVH_ULOAD)
        v.aux_int = int32_to_aux_int(off1 - off2)
        v.aux = sym_to_aux(sym)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP_ARMMOV_WADDR {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let ptr = v_0.args[0]
        let mem = v_1
        if not can_merge_sym(sym1, sym2) {
            break
        }
        v.reset(OP_ARMMOVH_ULOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_ARMMOV_HSTORE {
            break
        }
        let off2 = aux_int_to_int32(v_1.aux_int)
        let sym2 = aux_to_sym(v_1.aux)
        let x = v_1.args[1]
        let ptr2 = v_1.args[0]
        if not (sym == sym2 and off == off2 and is_same_ptr(ptr, ptr2)) {
            break
        }
        v.reset(OP_ARMMOVH_UREG)
        v.add_arg(x)
        return true
    }
    loop {
        if aux_int_to_int32(v.aux_int) != 0 {
            break
        }
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_ARMADD {
            break
        }
        let idx = v_0.args[1]
        let ptr = v_0.args[0]
        let mem = v_1
        if not (sym == nil) {
            break
        }
        v.reset(OP_ARMMOVH_ULOADIDX)
        v.add_arg3(ptr, idx, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_SB or not sym_is_ro(sym) {
            break
        }
        v.reset(OP_ARMMOV_WCONST)
        v.aux_int = int32_to_aux_int(read16(sym, off as int64, config.ctxt_field.arch.arch.byte_order) as int32)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armmovh_uloadidx cmd/compile/internal/ssa.rewriteValueARM_OpARMMOVHUloadidx
function rewrite_value_arm_op_armmovh_uloadidx(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let ptr = v_0
        let idx = v_1
        if v_2.op != OP_ARMMOV_HSTOREIDX {
            break
        }
        let x = v_2.args[2]
        let ptr2 = v_2.args[0]
        if idx != v_2.args[1] or not is_same_ptr(ptr, ptr2) {
            break
        }
        v.reset(OP_ARMMOVH_UREG)
        v.add_arg(x)
        return true
    }
    loop {
        let ptr = v_0
        if v_1.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        let mem = v_2
        v.reset(OP_ARMMOVH_ULOAD)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let ptr = v_1
        let mem = v_2
        v.reset(OP_ARMMOVH_ULOAD)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg2(ptr, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armmovh_ureg cmd/compile/internal/ssa.rewriteValueARM_OpARMMOVHUreg
function rewrite_value_arm_op_armmovh_ureg(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if x.op != OP_ARMMOVB_ULOAD {
            break
        }
        v.reset(OP_ARMMOV_WREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_ARMMOVH_ULOAD {
            break
        }
        v.reset(OP_ARMMOV_WREG)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_ARMAN_DCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_0.args[0]
        v.reset(OP_ARMAN_DCONST)
        v.aux_int = int32_to_aux_int(c & 0xffff)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_ARMMOVB_UREG {
            break
        }
        v.reset(OP_ARMMOV_WREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_ARMMOVH_UREG {
            break
        }
        v.reset(OP_ARMMOV_WREG)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        v.reset(OP_ARMMOV_WCONST)
        v.aux_int = int32_to_aux_int(c as uint16 as int32)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armmov_hload cmd/compile/internal/ssa.rewriteValueARM_OpARMMOVHload
function rewrite_value_arm_op_armmov_hload(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let b = v.block
    let config = b.func.config
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_ARMAD_DCONST {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let ptr = v_0.args[0]
        let mem = v_1
        v.reset(OP_ARMMOV_HLOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(sym)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_ARMSU_BCONST {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let ptr = v_0.args[0]
        let mem = v_1
        v.reset(OP_ARMMOV_HLOAD)
        v.aux_int = int32_to_aux_int(off1 - off2)
        v.aux = sym_to_aux(sym)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP_ARMMOV_WADDR {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let ptr = v_0.args[0]
        let mem = v_1
        if not can_merge_sym(sym1, sym2) {
            break
        }
        v.reset(OP_ARMMOV_HLOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_ARMMOV_HSTORE {
            break
        }
        let off2 = aux_int_to_int32(v_1.aux_int)
        let sym2 = aux_to_sym(v_1.aux)
        let x = v_1.args[1]
        let ptr2 = v_1.args[0]
        if not (sym == sym2 and off == off2 and is_same_ptr(ptr, ptr2)) {
            break
        }
        v.reset(OP_ARMMOV_HREG)
        v.add_arg(x)
        return true
    }
    loop {
        if aux_int_to_int32(v.aux_int) != 0 {
            break
        }
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_ARMADD {
            break
        }
        let idx = v_0.args[1]
        let ptr = v_0.args[0]
        let mem = v_1
        if not (sym == nil) {
            break
        }
        v.reset(OP_ARMMOV_HLOADIDX)
        v.add_arg3(ptr, idx, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_SB or not sym_is_ro(sym) {
            break
        }
        v.reset(OP_ARMMOV_WCONST)
        v.aux_int = int32_to_aux_int(read16(sym, off as int64, config.ctxt_field.arch.arch.byte_order) as int16 as int32)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armmov_hloadidx cmd/compile/internal/ssa.rewriteValueARM_OpARMMOVHloadidx
function rewrite_value_arm_op_armmov_hloadidx(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let ptr = v_0
        let idx = v_1
        if v_2.op != OP_ARMMOV_HSTOREIDX {
            break
        }
        let x = v_2.args[2]
        let ptr2 = v_2.args[0]
        if idx != v_2.args[1] or not is_same_ptr(ptr, ptr2) {
            break
        }
        v.reset(OP_ARMMOV_HREG)
        v.add_arg(x)
        return true
    }
    loop {
        let ptr = v_0
        if v_1.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        let mem = v_2
        v.reset(OP_ARMMOV_HLOAD)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let ptr = v_1
        let mem = v_2
        v.reset(OP_ARMMOV_HLOAD)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg2(ptr, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armmov_hreg cmd/compile/internal/ssa.rewriteValueARM_OpARMMOVHreg
function rewrite_value_arm_op_armmov_hreg(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if x.op != OP_ARMMOV_BLOAD {
            break
        }
        v.reset(OP_ARMMOV_WREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_ARMMOVB_ULOAD {
            break
        }
        v.reset(OP_ARMMOV_WREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_ARMMOV_HLOAD {
            break
        }
        v.reset(OP_ARMMOV_WREG)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_ARMAN_DCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_0.args[0]
        if not (c & 0x8000 == 0) {
            break
        }
        v.reset(OP_ARMAN_DCONST)
        v.aux_int = int32_to_aux_int(c & 0x7fff)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_ARMMOV_BREG {
            break
        }
        v.reset(OP_ARMMOV_WREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_ARMMOVB_UREG {
            break
        }
        v.reset(OP_ARMMOV_WREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_ARMMOV_HREG {
            break
        }
        v.reset(OP_ARMMOV_WREG)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        v.reset(OP_ARMMOV_WCONST)
        v.aux_int = int32_to_aux_int(c as int16 as int32)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armmov_hstore cmd/compile/internal/ssa.rewriteValueARM_OpARMMOVHstore
function rewrite_value_arm_op_armmov_hstore(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_ARMAD_DCONST {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let ptr = v_0.args[0]
        let val = v_1
        let mem = v_2
        v.reset(OP_ARMMOV_HSTORE)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, val, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_ARMSU_BCONST {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let ptr = v_0.args[0]
        let val = v_1
        let mem = v_2
        v.reset(OP_ARMMOV_HSTORE)
        v.aux_int = int32_to_aux_int(off1 - off2)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, val, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP_ARMMOV_WADDR {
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
        v.reset(OP_ARMMOV_HSTORE)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg3(ptr, val, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_ARMMOV_HREG {
            break
        }
        let x = v_1.args[0]
        let mem = v_2
        v.reset(OP_ARMMOV_HSTORE)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, x, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_ARMMOVH_UREG {
            break
        }
        let x = v_1.args[0]
        let mem = v_2
        v.reset(OP_ARMMOV_HSTORE)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, x, mem)
        return true
    }
    loop {
        if aux_int_to_int32(v.aux_int) != 0 {
            break
        }
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_ARMADD {
            break
        }
        let idx = v_0.args[1]
        let ptr = v_0.args[0]
        let val = v_1
        let mem = v_2
        if not (sym == nil) {
            break
        }
        v.reset(OP_ARMMOV_HSTOREIDX)
        v.add_arg4(ptr, idx, val, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armmov_hstoreidx cmd/compile/internal/ssa.rewriteValueARM_OpARMMOVHstoreidx
function rewrite_value_arm_op_armmov_hstoreidx(mutable v: &Value) -> boolean {
    let v_3 = v.args[3]
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let ptr = v_0
        if v_1.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        let val = v_2
        let mem = v_3
        v.reset(OP_ARMMOV_HSTORE)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg3(ptr, val, mem)
        return true
    }
    loop {
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let ptr = v_1
        let val = v_2
        let mem = v_3
        v.reset(OP_ARMMOV_HSTORE)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg3(ptr, val, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armmov_wload cmd/compile/internal/ssa.rewriteValueARM_OpARMMOVWload
function rewrite_value_arm_op_armmov_wload(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let b = v.block
    let config = b.func.config
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_ARMAD_DCONST {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let ptr = v_0.args[0]
        let mem = v_1
        v.reset(OP_ARMMOV_WLOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(sym)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_ARMSU_BCONST {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let ptr = v_0.args[0]
        let mem = v_1
        v.reset(OP_ARMMOV_WLOAD)
        v.aux_int = int32_to_aux_int(off1 - off2)
        v.aux = sym_to_aux(sym)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP_ARMMOV_WADDR {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let ptr = v_0.args[0]
        let mem = v_1
        if not can_merge_sym(sym1, sym2) {
            break
        }
        v.reset(OP_ARMMOV_WLOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_ARMMOV_WSTORE {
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
        if aux_int_to_int32(v.aux_int) != 0 {
            break
        }
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_ARMADD {
            break
        }
        let idx = v_0.args[1]
        let ptr = v_0.args[0]
        let mem = v_1
        if not (sym == nil) {
            break
        }
        v.reset(OP_ARMMOV_WLOADIDX)
        v.add_arg3(ptr, idx, mem)
        return true
    }
    loop {
        if aux_int_to_int32(v.aux_int) != 0 {
            break
        }
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_ARMAD_DSHIFT_LL {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let idx = v_0.args[1]
        let ptr = v_0.args[0]
        let mem = v_1
        if not (sym == nil) {
            break
        }
        v.reset(OP_ARMMOV_WLOADSHIFT_LL)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg3(ptr, idx, mem)
        return true
    }
    loop {
        if aux_int_to_int32(v.aux_int) != 0 {
            break
        }
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_ARMAD_DSHIFT_RL {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let idx = v_0.args[1]
        let ptr = v_0.args[0]
        let mem = v_1
        if not (sym == nil) {
            break
        }
        v.reset(OP_ARMMOV_WLOADSHIFT_RL)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg3(ptr, idx, mem)
        return true
    }
    loop {
        if aux_int_to_int32(v.aux_int) != 0 {
            break
        }
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_ARMAD_DSHIFT_RA {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let idx = v_0.args[1]
        let ptr = v_0.args[0]
        let mem = v_1
        if not (sym == nil) {
            break
        }
        v.reset(OP_ARMMOV_WLOADSHIFT_RA)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg3(ptr, idx, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_SB or not sym_is_ro(sym) {
            break
        }
        v.reset(OP_ARMMOV_WCONST)
        v.aux_int = int32_to_aux_int(read32(sym, off as int64, config.ctxt_field.arch.arch.byte_order) as int32)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armmov_wloadidx cmd/compile/internal/ssa.rewriteValueARM_OpARMMOVWloadidx
function rewrite_value_arm_op_armmov_wloadidx(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let ptr = v_0
        let idx = v_1
        if v_2.op != OP_ARMMOV_WSTOREIDX {
            break
        }
        let x = v_2.args[2]
        let ptr2 = v_2.args[0]
        if idx != v_2.args[1] or not is_same_ptr(ptr, ptr2) {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let ptr = v_0
        if v_1.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        let mem = v_2
        v.reset(OP_ARMMOV_WLOAD)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let ptr = v_1
        let mem = v_2
        v.reset(OP_ARMMOV_WLOAD)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let ptr = v_0
        if v_1.op != OP_ARMSL_LCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        let idx = v_1.args[0]
        let mem = v_2
        v.reset(OP_ARMMOV_WLOADSHIFT_LL)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg3(ptr, idx, mem)
        return true
    }
    loop {
        if v_0.op != OP_ARMSL_LCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let idx = v_0.args[0]
        let ptr = v_1
        let mem = v_2
        v.reset(OP_ARMMOV_WLOADSHIFT_LL)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg3(ptr, idx, mem)
        return true
    }
    loop {
        let ptr = v_0
        if v_1.op != OP_ARMSR_LCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        let idx = v_1.args[0]
        let mem = v_2
        v.reset(OP_ARMMOV_WLOADSHIFT_RL)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg3(ptr, idx, mem)
        return true
    }
    loop {
        if v_0.op != OP_ARMSR_LCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let idx = v_0.args[0]
        let ptr = v_1
        let mem = v_2
        v.reset(OP_ARMMOV_WLOADSHIFT_RL)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg3(ptr, idx, mem)
        return true
    }
    loop {
        let ptr = v_0
        if v_1.op != OP_ARMSR_ACONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        let idx = v_1.args[0]
        let mem = v_2
        v.reset(OP_ARMMOV_WLOADSHIFT_RA)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg3(ptr, idx, mem)
        return true
    }
    loop {
        if v_0.op != OP_ARMSR_ACONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let idx = v_0.args[0]
        let ptr = v_1
        let mem = v_2
        v.reset(OP_ARMMOV_WLOADSHIFT_RA)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg3(ptr, idx, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armmov_wloadshift_ll cmd/compile/internal/ssa.rewriteValueARM_OpARMMOVWloadshiftLL
function rewrite_value_arm_op_armmov_wloadshift_ll(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let c = aux_int_to_int32(v.aux_int)
        let ptr = v_0
        let idx = v_1
        if v_2.op != OP_ARMMOV_WSTORESHIFT_LL {
            break
        }
        let d = aux_int_to_int32(v_2.aux_int)
        let x = v_2.args[2]
        let ptr2 = v_2.args[0]
        if idx != v_2.args[1] or not (c == d and is_same_ptr(ptr, ptr2)) {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let d = aux_int_to_int32(v.aux_int)
        let ptr = v_0
        if v_1.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        let mem = v_2
        v.reset(OP_ARMMOV_WLOAD)
        v.aux_int = int32_to_aux_int(((c as uint32) << (d as uint64)) as int32)
        v.add_arg2(ptr, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armmov_wloadshift_ra cmd/compile/internal/ssa.rewriteValueARM_OpARMMOVWloadshiftRA
function rewrite_value_arm_op_armmov_wloadshift_ra(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let c = aux_int_to_int32(v.aux_int)
        let ptr = v_0
        let idx = v_1
        if v_2.op != OP_ARMMOV_WSTORESHIFT_RA {
            break
        }
        let d = aux_int_to_int32(v_2.aux_int)
        let x = v_2.args[2]
        let ptr2 = v_2.args[0]
        if idx != v_2.args[1] or not (c == d and is_same_ptr(ptr, ptr2)) {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let d = aux_int_to_int32(v.aux_int)
        let ptr = v_0
        if v_1.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        let mem = v_2
        v.reset(OP_ARMMOV_WLOAD)
        v.aux_int = int32_to_aux_int(c >> (d as uint64))
        v.add_arg2(ptr, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armmov_wloadshift_rl cmd/compile/internal/ssa.rewriteValueARM_OpARMMOVWloadshiftRL
function rewrite_value_arm_op_armmov_wloadshift_rl(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let c = aux_int_to_int32(v.aux_int)
        let ptr = v_0
        let idx = v_1
        if v_2.op != OP_ARMMOV_WSTORESHIFT_RL {
            break
        }
        let d = aux_int_to_int32(v_2.aux_int)
        let x = v_2.args[2]
        let ptr2 = v_2.args[0]
        if idx != v_2.args[1] or not (c == d and is_same_ptr(ptr, ptr2)) {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let d = aux_int_to_int32(v.aux_int)
        let ptr = v_0
        if v_1.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        let mem = v_2
        v.reset(OP_ARMMOV_WLOAD)
        v.aux_int = int32_to_aux_int(((c as uint32) >> (d as uint64)) as int32)
        v.add_arg2(ptr, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armmov_wnop cmd/compile/internal/ssa.rewriteValueARM_OpARMMOVWnop
function rewrite_value_arm_op_armmov_wnop(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        v.reset(OP_ARMMOV_WCONST)
        v.aux_int = int32_to_aux_int(c)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armmov_wreg cmd/compile/internal/ssa.rewriteValueARM_OpARMMOVWreg
function rewrite_value_arm_op_armmov_wreg(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if not (x.uses == 1) {
            break
        }
        v.reset(OP_ARMMOV_WNOP)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        v.reset(OP_ARMMOV_WCONST)
        v.aux_int = int32_to_aux_int(c)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armmov_wstore cmd/compile/internal/ssa.rewriteValueARM_OpARMMOVWstore
function rewrite_value_arm_op_armmov_wstore(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_ARMAD_DCONST {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let ptr = v_0.args[0]
        let val = v_1
        let mem = v_2
        v.reset(OP_ARMMOV_WSTORE)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, val, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_ARMSU_BCONST {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let ptr = v_0.args[0]
        let val = v_1
        let mem = v_2
        v.reset(OP_ARMMOV_WSTORE)
        v.aux_int = int32_to_aux_int(off1 - off2)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, val, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP_ARMMOV_WADDR {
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
        v.reset(OP_ARMMOV_WSTORE)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg3(ptr, val, mem)
        return true
    }
    loop {
        if aux_int_to_int32(v.aux_int) != 0 {
            break
        }
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_ARMADD {
            break
        }
        let idx = v_0.args[1]
        let ptr = v_0.args[0]
        let val = v_1
        let mem = v_2
        if not (sym == nil) {
            break
        }
        v.reset(OP_ARMMOV_WSTOREIDX)
        v.add_arg4(ptr, idx, val, mem)
        return true
    }
    loop {
        if aux_int_to_int32(v.aux_int) != 0 {
            break
        }
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_ARMAD_DSHIFT_LL {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let idx = v_0.args[1]
        let ptr = v_0.args[0]
        let val = v_1
        let mem = v_2
        if not (sym == nil) {
            break
        }
        v.reset(OP_ARMMOV_WSTORESHIFT_LL)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg4(ptr, idx, val, mem)
        return true
    }
    loop {
        if aux_int_to_int32(v.aux_int) != 0 {
            break
        }
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_ARMAD_DSHIFT_RL {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let idx = v_0.args[1]
        let ptr = v_0.args[0]
        let val = v_1
        let mem = v_2
        if not (sym == nil) {
            break
        }
        v.reset(OP_ARMMOV_WSTORESHIFT_RL)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg4(ptr, idx, val, mem)
        return true
    }
    loop {
        if aux_int_to_int32(v.aux_int) != 0 {
            break
        }
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_ARMAD_DSHIFT_RA {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let idx = v_0.args[1]
        let ptr = v_0.args[0]
        let val = v_1
        let mem = v_2
        if not (sym == nil) {
            break
        }
        v.reset(OP_ARMMOV_WSTORESHIFT_RA)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg4(ptr, idx, val, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armmov_wstoreidx cmd/compile/internal/ssa.rewriteValueARM_OpARMMOVWstoreidx
function rewrite_value_arm_op_armmov_wstoreidx(mutable v: &Value) -> boolean {
    let v_3 = v.args[3]
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let ptr = v_0
        if v_1.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        let val = v_2
        let mem = v_3
        v.reset(OP_ARMMOV_WSTORE)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg3(ptr, val, mem)
        return true
    }
    loop {
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let ptr = v_1
        let val = v_2
        let mem = v_3
        v.reset(OP_ARMMOV_WSTORE)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg3(ptr, val, mem)
        return true
    }
    loop {
        let ptr = v_0
        if v_1.op != OP_ARMSL_LCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        let idx = v_1.args[0]
        let val = v_2
        let mem = v_3
        v.reset(OP_ARMMOV_WSTORESHIFT_LL)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg4(ptr, idx, val, mem)
        return true
    }
    loop {
        if v_0.op != OP_ARMSL_LCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let idx = v_0.args[0]
        let ptr = v_1
        let val = v_2
        let mem = v_3
        v.reset(OP_ARMMOV_WSTORESHIFT_LL)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg4(ptr, idx, val, mem)
        return true
    }
    loop {
        let ptr = v_0
        if v_1.op != OP_ARMSR_LCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        let idx = v_1.args[0]
        let val = v_2
        let mem = v_3
        v.reset(OP_ARMMOV_WSTORESHIFT_RL)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg4(ptr, idx, val, mem)
        return true
    }
    loop {
        if v_0.op != OP_ARMSR_LCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let idx = v_0.args[0]
        let ptr = v_1
        let val = v_2
        let mem = v_3
        v.reset(OP_ARMMOV_WSTORESHIFT_RL)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg4(ptr, idx, val, mem)
        return true
    }
    loop {
        let ptr = v_0
        if v_1.op != OP_ARMSR_ACONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        let idx = v_1.args[0]
        let val = v_2
        let mem = v_3
        v.reset(OP_ARMMOV_WSTORESHIFT_RA)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg4(ptr, idx, val, mem)
        return true
    }
    loop {
        if v_0.op != OP_ARMSR_ACONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let idx = v_0.args[0]
        let ptr = v_1
        let val = v_2
        let mem = v_3
        v.reset(OP_ARMMOV_WSTORESHIFT_RA)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg4(ptr, idx, val, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armmov_wstoreshift_ll cmd/compile/internal/ssa.rewriteValueARM_OpARMMOVWstoreshiftLL
function rewrite_value_arm_op_armmov_wstoreshift_ll(mutable v: &Value) -> boolean {
    let v_3 = v.args[3]
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let d = aux_int_to_int32(v.aux_int)
        let ptr = v_0
        if v_1.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        let val = v_2
        let mem = v_3
        v.reset(OP_ARMMOV_WSTORE)
        v.aux_int = int32_to_aux_int(((c as uint32) << (d as uint64)) as int32)
        v.add_arg3(ptr, val, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armmov_wstoreshift_ra cmd/compile/internal/ssa.rewriteValueARM_OpARMMOVWstoreshiftRA
function rewrite_value_arm_op_armmov_wstoreshift_ra(mutable v: &Value) -> boolean {
    let v_3 = v.args[3]
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let d = aux_int_to_int32(v.aux_int)
        let ptr = v_0
        if v_1.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        let val = v_2
        let mem = v_3
        v.reset(OP_ARMMOV_WSTORE)
        v.aux_int = int32_to_aux_int(c >> (d as uint64))
        v.add_arg3(ptr, val, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armmov_wstoreshift_rl cmd/compile/internal/ssa.rewriteValueARM_OpARMMOVWstoreshiftRL
function rewrite_value_arm_op_armmov_wstoreshift_rl(mutable v: &Value) -> boolean {
    let v_3 = v.args[3]
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let d = aux_int_to_int32(v.aux_int)
        let ptr = v_0
        if v_1.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        let val = v_2
        let mem = v_3
        v.reset(OP_ARMMOV_WSTORE)
        v.aux_int = int32_to_aux_int(((c as uint32) >> (d as uint64)) as int32)
        v.add_arg3(ptr, val, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armmul cmd/compile/internal/ssa.rewriteValueARM_OpARMMUL
function rewrite_value_arm_op_armmul(mutable v: &Value) -> boolean {
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    let mutable b = v.block
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                if v_1.op != OP_ARMMOV_WCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int32(v_1.aux_int)
                if not (c as int32 == -1) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_ARMRS_BCONST)
                v.aux_int = int32_to_aux_int(0)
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
                if v_1.op != OP_ARMMOV_WCONST or aux_int_to_int32(v_1.aux_int) != 0 {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_ARMMOV_WCONST)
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
                let x = v_0
                if v_1.op != OP_ARMMOV_WCONST or aux_int_to_int32(v_1.aux_int) != 1 {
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
                if v_1.op != OP_ARMMOV_WCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int32(v_1.aux_int)
                if not is_power_of_two(c) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_ARMSL_LCONST)
                v.aux_int = int32_to_aux_int(log32(c) as int32)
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
                if v_1.op != OP_ARMMOV_WCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int32(v_1.aux_int)
                if not (is_power_of_two(c - 1) and c >= 3) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_ARMAD_DSHIFT_LL)
                v.aux_int = int32_to_aux_int(log32(c - 1) as int32)
                v.add_arg2(x, x)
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
                if v_1.op != OP_ARMMOV_WCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int32(v_1.aux_int)
                if not (is_power_of_two(c + 1) and c >= 7) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_ARMRS_BSHIFT_LL)
                v.aux_int = int32_to_aux_int(log32(c + 1) as int32)
                v.add_arg2(x, x)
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
                if v_1.op != OP_ARMMOV_WCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int32(v_1.aux_int)
                if not (c % 3 == 0 and is_power_of_two(c / 3)) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_ARMSL_LCONST)
                v.aux_int = int32_to_aux_int(log32(c / 3) as int32)
                let mutable v0 = b.new_value0(v.pos, OP_ARMAD_DSHIFT_LL, x.type)
                v0.aux_int = int32_to_aux_int(1)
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
                if v_1.op != OP_ARMMOV_WCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int32(v_1.aux_int)
                if not (c % 5 == 0 and is_power_of_two(c / 5)) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_ARMSL_LCONST)
                v.aux_int = int32_to_aux_int(log32(c / 5) as int32)
                let mutable v0 = b.new_value0(v.pos, OP_ARMAD_DSHIFT_LL, x.type)
                v0.aux_int = int32_to_aux_int(2)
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
                if v_1.op != OP_ARMMOV_WCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int32(v_1.aux_int)
                if not (c % 7 == 0 and is_power_of_two(c / 7)) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_ARMSL_LCONST)
                v.aux_int = int32_to_aux_int(log32(c / 7) as int32)
                let mutable v0 = b.new_value0(v.pos, OP_ARMRS_BSHIFT_LL, x.type)
                v0.aux_int = int32_to_aux_int(3)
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
                if v_1.op != OP_ARMMOV_WCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int32(v_1.aux_int)
                if not (c % 9 == 0 and is_power_of_two(c / 9)) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_ARMSL_LCONST)
                v.aux_int = int32_to_aux_int(log32(c / 9) as int32)
                let mutable v0 = b.new_value0(v.pos, OP_ARMAD_DSHIFT_LL, x.type)
                v0.aux_int = int32_to_aux_int(3)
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
                if v_0.op != OP_ARMMOV_WCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int32(v_0.aux_int)
                if v_1.op != OP_ARMMOV_WCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let d = aux_int_to_int32(v_1.aux_int)
                v.reset(OP_ARMMOV_WCONST)
                v.aux_int = int32_to_aux_int(c * d)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    return false
}

//go:linkname rewrite_value_arm_op_armmula cmd/compile/internal/ssa.rewriteValueARM_OpARMMULA
function rewrite_value_arm_op_armmula(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        if v_1.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        let a = v_2
        if not (c == -1) {
            break
        }
        v.reset(OP_ARMSUB)
        v.add_arg2(a, x)
        return true
    }
    loop {
        if v_1.op != OP_ARMMOV_WCONST or aux_int_to_int32(v_1.aux_int) != 0 {
            break
        }
        let a = v_2
        v.copy_of(a)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_ARMMOV_WCONST or aux_int_to_int32(v_1.aux_int) != 1 {
            break
        }
        let a = v_2
        v.reset(OP_ARMADD)
        v.add_arg2(x, a)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        let a = v_2
        if not is_power_of_two(c) {
            break
        }
        v.reset(OP_ARMADD)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSL_LCONST, x.type)
        v0.aux_int = int32_to_aux_int(log32(c) as int32)
        v0.add_arg(x)
        v.add_arg2(v0, a)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        let a = v_2
        if not (is_power_of_two(c - 1) and c >= 3) {
            break
        }
        v.reset(OP_ARMADD)
        let mutable v0 = b.new_value0(v.pos, OP_ARMAD_DSHIFT_LL, x.type)
        v0.aux_int = int32_to_aux_int(log32(c - 1) as int32)
        v0.add_arg2(x, x)
        v.add_arg2(v0, a)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        let a = v_2
        if not (is_power_of_two(c + 1) and c >= 7) {
            break
        }
        v.reset(OP_ARMADD)
        let mutable v0 = b.new_value0(v.pos, OP_ARMRS_BSHIFT_LL, x.type)
        v0.aux_int = int32_to_aux_int(log32(c + 1) as int32)
        v0.add_arg2(x, x)
        v.add_arg2(v0, a)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        let a = v_2
        if not (c % 3 == 0 and is_power_of_two(c / 3)) {
            break
        }
        v.reset(OP_ARMADD)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSL_LCONST, x.type)
        v0.aux_int = int32_to_aux_int(log32(c / 3) as int32)
        let mutable v1 = b.new_value0(v.pos, OP_ARMAD_DSHIFT_LL, x.type)
        v1.aux_int = int32_to_aux_int(1)
        v1.add_arg2(x, x)
        v0.add_arg(v1)
        v.add_arg2(v0, a)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        let a = v_2
        if not (c % 5 == 0 and is_power_of_two(c / 5)) {
            break
        }
        v.reset(OP_ARMADD)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSL_LCONST, x.type)
        v0.aux_int = int32_to_aux_int(log32(c / 5) as int32)
        let mutable v1 = b.new_value0(v.pos, OP_ARMAD_DSHIFT_LL, x.type)
        v1.aux_int = int32_to_aux_int(2)
        v1.add_arg2(x, x)
        v0.add_arg(v1)
        v.add_arg2(v0, a)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        let a = v_2
        if not (c % 7 == 0 and is_power_of_two(c / 7)) {
            break
        }
        v.reset(OP_ARMADD)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSL_LCONST, x.type)
        v0.aux_int = int32_to_aux_int(log32(c / 7) as int32)
        let mutable v1 = b.new_value0(v.pos, OP_ARMRS_BSHIFT_LL, x.type)
        v1.aux_int = int32_to_aux_int(3)
        v1.add_arg2(x, x)
        v0.add_arg(v1)
        v.add_arg2(v0, a)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        let a = v_2
        if not (c % 9 == 0 and is_power_of_two(c / 9)) {
            break
        }
        v.reset(OP_ARMADD)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSL_LCONST, x.type)
        v0.aux_int = int32_to_aux_int(log32(c / 9) as int32)
        let mutable v1 = b.new_value0(v.pos, OP_ARMAD_DSHIFT_LL, x.type)
        v1.aux_int = int32_to_aux_int(3)
        v1.add_arg2(x, x)
        v0.add_arg(v1)
        v.add_arg2(v0, a)
        return true
    }
    loop {
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        let a = v_2
        if not (c == -1) {
            break
        }
        v.reset(OP_ARMSUB)
        v.add_arg2(a, x)
        return true
    }
    loop {
        if v_0.op != OP_ARMMOV_WCONST or aux_int_to_int32(v_0.aux_int) != 0 {
            break
        }
        let a = v_2
        v.copy_of(a)
        return true
    }
    loop {
        if v_0.op != OP_ARMMOV_WCONST or aux_int_to_int32(v_0.aux_int) != 1 {
            break
        }
        let x = v_1
        let a = v_2
        v.reset(OP_ARMADD)
        v.add_arg2(x, a)
        return true
    }
    loop {
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        let a = v_2
        if not is_power_of_two(c) {
            break
        }
        v.reset(OP_ARMADD)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSL_LCONST, x.type)
        v0.aux_int = int32_to_aux_int(log32(c) as int32)
        v0.add_arg(x)
        v.add_arg2(v0, a)
        return true
    }
    loop {
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        let a = v_2
        if not (is_power_of_two(c - 1) and c >= 3) {
            break
        }
        v.reset(OP_ARMADD)
        let mutable v0 = b.new_value0(v.pos, OP_ARMAD_DSHIFT_LL, x.type)
        v0.aux_int = int32_to_aux_int(log32(c - 1) as int32)
        v0.add_arg2(x, x)
        v.add_arg2(v0, a)
        return true
    }
    loop {
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        let a = v_2
        if not (is_power_of_two(c + 1) and c >= 7) {
            break
        }
        v.reset(OP_ARMADD)
        let mutable v0 = b.new_value0(v.pos, OP_ARMRS_BSHIFT_LL, x.type)
        v0.aux_int = int32_to_aux_int(log32(c + 1) as int32)
        v0.add_arg2(x, x)
        v.add_arg2(v0, a)
        return true
    }
    loop {
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        let a = v_2
        if not (c % 3 == 0 and is_power_of_two(c / 3)) {
            break
        }
        v.reset(OP_ARMADD)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSL_LCONST, x.type)
        v0.aux_int = int32_to_aux_int(log32(c / 3) as int32)
        let mutable v1 = b.new_value0(v.pos, OP_ARMAD_DSHIFT_LL, x.type)
        v1.aux_int = int32_to_aux_int(1)
        v1.add_arg2(x, x)
        v0.add_arg(v1)
        v.add_arg2(v0, a)
        return true
    }
    loop {
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        let a = v_2
        if not (c % 5 == 0 and is_power_of_two(c / 5)) {
            break
        }
        v.reset(OP_ARMADD)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSL_LCONST, x.type)
        v0.aux_int = int32_to_aux_int(log32(c / 5) as int32)
        let mutable v1 = b.new_value0(v.pos, OP_ARMAD_DSHIFT_LL, x.type)
        v1.aux_int = int32_to_aux_int(2)
        v1.add_arg2(x, x)
        v0.add_arg(v1)
        v.add_arg2(v0, a)
        return true
    }
    loop {
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        let a = v_2
        if not (c % 7 == 0 and is_power_of_two(c / 7)) {
            break
        }
        v.reset(OP_ARMADD)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSL_LCONST, x.type)
        v0.aux_int = int32_to_aux_int(log32(c / 7) as int32)
        let mutable v1 = b.new_value0(v.pos, OP_ARMRS_BSHIFT_LL, x.type)
        v1.aux_int = int32_to_aux_int(3)
        v1.add_arg2(x, x)
        v0.add_arg(v1)
        v.add_arg2(v0, a)
        return true
    }
    loop {
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        let a = v_2
        if not (c % 9 == 0 and is_power_of_two(c / 9)) {
            break
        }
        v.reset(OP_ARMADD)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSL_LCONST, x.type)
        v0.aux_int = int32_to_aux_int(log32(c / 9) as int32)
        let mutable v1 = b.new_value0(v.pos, OP_ARMAD_DSHIFT_LL, x.type)
        v1.aux_int = int32_to_aux_int(3)
        v1.add_arg2(x, x)
        v0.add_arg(v1)
        v.add_arg2(v0, a)
        return true
    }
    loop {
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        if v_1.op != OP_ARMMOV_WCONST {
            break
        }
        let d = aux_int_to_int32(v_1.aux_int)
        let a = v_2
        v.reset(OP_ARMAD_DCONST)
        v.aux_int = int32_to_aux_int(c * d)
        v.add_arg(a)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armmuld cmd/compile/internal/ssa.rewriteValueARM_OpARMMULD
function rewrite_value_arm_op_armmuld(mutable v: &Value) -> boolean {
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                if v_0.op != OP_ARMNEGD {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let x = v_0.args[0]
                let y = v_1
                if not (buildcfg::goarm.version >= 6) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_ARMNMULD)
                v.add_arg2(x, y)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    return false
}

//go:linkname rewrite_value_arm_op_armmulf cmd/compile/internal/ssa.rewriteValueARM_OpARMMULF
function rewrite_value_arm_op_armmulf(mutable v: &Value) -> boolean {
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                if v_0.op != OP_ARMNEGF {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let x = v_0.args[0]
                let y = v_1
                if not (buildcfg::goarm.version >= 6) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_ARMNMULF)
                v.add_arg2(x, y)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    return false
}

//go:linkname rewrite_value_arm_op_armmuls cmd/compile/internal/ssa.rewriteValueARM_OpARMMULS
function rewrite_value_arm_op_armmuls(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        if v_1.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        let a = v_2
        if not (c == -1) {
            break
        }
        v.reset(OP_ARMADD)
        v.add_arg2(a, x)
        return true
    }
    loop {
        if v_1.op != OP_ARMMOV_WCONST or aux_int_to_int32(v_1.aux_int) != 0 {
            break
        }
        let a = v_2
        v.copy_of(a)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_ARMMOV_WCONST or aux_int_to_int32(v_1.aux_int) != 1 {
            break
        }
        let a = v_2
        v.reset(OP_ARMRSB)
        v.add_arg2(x, a)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        let a = v_2
        if not is_power_of_two(c) {
            break
        }
        v.reset(OP_ARMRSB)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSL_LCONST, x.type)
        v0.aux_int = int32_to_aux_int(log32(c) as int32)
        v0.add_arg(x)
        v.add_arg2(v0, a)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        let a = v_2
        if not (is_power_of_two(c - 1) and c >= 3) {
            break
        }
        v.reset(OP_ARMRSB)
        let mutable v0 = b.new_value0(v.pos, OP_ARMAD_DSHIFT_LL, x.type)
        v0.aux_int = int32_to_aux_int(log32(c - 1) as int32)
        v0.add_arg2(x, x)
        v.add_arg2(v0, a)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        let a = v_2
        if not (is_power_of_two(c + 1) and c >= 7) {
            break
        }
        v.reset(OP_ARMRSB)
        let mutable v0 = b.new_value0(v.pos, OP_ARMRS_BSHIFT_LL, x.type)
        v0.aux_int = int32_to_aux_int(log32(c + 1) as int32)
        v0.add_arg2(x, x)
        v.add_arg2(v0, a)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        let a = v_2
        if not (c % 3 == 0 and is_power_of_two(c / 3)) {
            break
        }
        v.reset(OP_ARMRSB)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSL_LCONST, x.type)
        v0.aux_int = int32_to_aux_int(log32(c / 3) as int32)
        let mutable v1 = b.new_value0(v.pos, OP_ARMAD_DSHIFT_LL, x.type)
        v1.aux_int = int32_to_aux_int(1)
        v1.add_arg2(x, x)
        v0.add_arg(v1)
        v.add_arg2(v0, a)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        let a = v_2
        if not (c % 5 == 0 and is_power_of_two(c / 5)) {
            break
        }
        v.reset(OP_ARMRSB)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSL_LCONST, x.type)
        v0.aux_int = int32_to_aux_int(log32(c / 5) as int32)
        let mutable v1 = b.new_value0(v.pos, OP_ARMAD_DSHIFT_LL, x.type)
        v1.aux_int = int32_to_aux_int(2)
        v1.add_arg2(x, x)
        v0.add_arg(v1)
        v.add_arg2(v0, a)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        let a = v_2
        if not (c % 7 == 0 and is_power_of_two(c / 7)) {
            break
        }
        v.reset(OP_ARMRSB)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSL_LCONST, x.type)
        v0.aux_int = int32_to_aux_int(log32(c / 7) as int32)
        let mutable v1 = b.new_value0(v.pos, OP_ARMRS_BSHIFT_LL, x.type)
        v1.aux_int = int32_to_aux_int(3)
        v1.add_arg2(x, x)
        v0.add_arg(v1)
        v.add_arg2(v0, a)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        let a = v_2
        if not (c % 9 == 0 and is_power_of_two(c / 9)) {
            break
        }
        v.reset(OP_ARMRSB)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSL_LCONST, x.type)
        v0.aux_int = int32_to_aux_int(log32(c / 9) as int32)
        let mutable v1 = b.new_value0(v.pos, OP_ARMAD_DSHIFT_LL, x.type)
        v1.aux_int = int32_to_aux_int(3)
        v1.add_arg2(x, x)
        v0.add_arg(v1)
        v.add_arg2(v0, a)
        return true
    }
    loop {
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        let a = v_2
        if not (c == -1) {
            break
        }
        v.reset(OP_ARMADD)
        v.add_arg2(a, x)
        return true
    }
    loop {
        if v_0.op != OP_ARMMOV_WCONST or aux_int_to_int32(v_0.aux_int) != 0 {
            break
        }
        let a = v_2
        v.copy_of(a)
        return true
    }
    loop {
        if v_0.op != OP_ARMMOV_WCONST or aux_int_to_int32(v_0.aux_int) != 1 {
            break
        }
        let x = v_1
        let a = v_2
        v.reset(OP_ARMRSB)
        v.add_arg2(x, a)
        return true
    }
    loop {
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        let a = v_2
        if not is_power_of_two(c) {
            break
        }
        v.reset(OP_ARMRSB)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSL_LCONST, x.type)
        v0.aux_int = int32_to_aux_int(log32(c) as int32)
        v0.add_arg(x)
        v.add_arg2(v0, a)
        return true
    }
    loop {
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        let a = v_2
        if not (is_power_of_two(c - 1) and c >= 3) {
            break
        }
        v.reset(OP_ARMRSB)
        let mutable v0 = b.new_value0(v.pos, OP_ARMAD_DSHIFT_LL, x.type)
        v0.aux_int = int32_to_aux_int(log32(c - 1) as int32)
        v0.add_arg2(x, x)
        v.add_arg2(v0, a)
        return true
    }
    loop {
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        let a = v_2
        if not (is_power_of_two(c + 1) and c >= 7) {
            break
        }
        v.reset(OP_ARMRSB)
        let mutable v0 = b.new_value0(v.pos, OP_ARMRS_BSHIFT_LL, x.type)
        v0.aux_int = int32_to_aux_int(log32(c + 1) as int32)
        v0.add_arg2(x, x)
        v.add_arg2(v0, a)
        return true
    }
    loop {
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        let a = v_2
        if not (c % 3 == 0 and is_power_of_two(c / 3)) {
            break
        }
        v.reset(OP_ARMRSB)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSL_LCONST, x.type)
        v0.aux_int = int32_to_aux_int(log32(c / 3) as int32)
        let mutable v1 = b.new_value0(v.pos, OP_ARMAD_DSHIFT_LL, x.type)
        v1.aux_int = int32_to_aux_int(1)
        v1.add_arg2(x, x)
        v0.add_arg(v1)
        v.add_arg2(v0, a)
        return true
    }
    loop {
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        let a = v_2
        if not (c % 5 == 0 and is_power_of_two(c / 5)) {
            break
        }
        v.reset(OP_ARMRSB)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSL_LCONST, x.type)
        v0.aux_int = int32_to_aux_int(log32(c / 5) as int32)
        let mutable v1 = b.new_value0(v.pos, OP_ARMAD_DSHIFT_LL, x.type)
        v1.aux_int = int32_to_aux_int(2)
        v1.add_arg2(x, x)
        v0.add_arg(v1)
        v.add_arg2(v0, a)
        return true
    }
    loop {
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        let a = v_2
        if not (c % 7 == 0 and is_power_of_two(c / 7)) {
            break
        }
        v.reset(OP_ARMRSB)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSL_LCONST, x.type)
        v0.aux_int = int32_to_aux_int(log32(c / 7) as int32)
        let mutable v1 = b.new_value0(v.pos, OP_ARMRS_BSHIFT_LL, x.type)
        v1.aux_int = int32_to_aux_int(3)
        v1.add_arg2(x, x)
        v0.add_arg(v1)
        v.add_arg2(v0, a)
        return true
    }
    loop {
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        let a = v_2
        if not (c % 9 == 0 and is_power_of_two(c / 9)) {
            break
        }
        v.reset(OP_ARMRSB)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSL_LCONST, x.type)
        v0.aux_int = int32_to_aux_int(log32(c / 9) as int32)
        let mutable v1 = b.new_value0(v.pos, OP_ARMAD_DSHIFT_LL, x.type)
        v1.aux_int = int32_to_aux_int(3)
        v1.add_arg2(x, x)
        v0.add_arg(v1)
        v.add_arg2(v0, a)
        return true
    }
    loop {
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        if v_1.op != OP_ARMMOV_WCONST {
            break
        }
        let d = aux_int_to_int32(v_1.aux_int)
        let a = v_2
        v.reset(OP_ARMSU_BCONST)
        v.aux_int = int32_to_aux_int(c * d)
        v.add_arg(a)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armmvn cmd/compile/internal/ssa.rewriteValueARM_OpARMMVN
function rewrite_value_arm_op_armmvn(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        v.reset(OP_ARMMOV_WCONST)
        v.aux_int = int32_to_aux_int(~c)
        return true
    }
    loop {
        if v_0.op != OP_ARMSL_LCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_0.args[0]
        v.reset(OP_ARMMV_NSHIFT_LL)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_ARMSR_LCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_0.args[0]
        v.reset(OP_ARMMV_NSHIFT_RL)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_ARMSR_ACONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_0.args[0]
        v.reset(OP_ARMMV_NSHIFT_RA)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_ARMSLL {
            break
        }
        let y = v_0.args[1]
        let x = v_0.args[0]
        v.reset(OP_ARMMV_NSHIFT_L_LREG)
        v.add_arg2(x, y)
        return true
    }
    loop {
        if v_0.op != OP_ARMSRL {
            break
        }
        let y = v_0.args[1]
        let x = v_0.args[0]
        v.reset(OP_ARMMV_NSHIFT_R_LREG)
        v.add_arg2(x, y)
        return true
    }
    loop {
        if v_0.op != OP_ARMSRA {
            break
        }
        let y = v_0.args[1]
        let x = v_0.args[0]
        v.reset(OP_ARMMV_NSHIFT_R_AREG)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armmv_nshift_ll cmd/compile/internal/ssa.rewriteValueARM_OpARMMVNshiftLL
function rewrite_value_arm_op_armmv_nshift_ll(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let d = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        v.reset(OP_ARMMOV_WCONST)
        v.aux_int = int32_to_aux_int(~(c << (d as uint64)))
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armmv_nshift_l_lreg cmd/compile/internal/ssa.rewriteValueARM_OpARMMVNshiftLLreg
function rewrite_value_arm_op_armmv_nshift_l_lreg(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if v_1.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        if not (0 <= c and c < 32) {
            break
        }
        v.reset(OP_ARMMV_NSHIFT_LL)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armmv_nshift_ra cmd/compile/internal/ssa.rewriteValueARM_OpARMMVNshiftRA
function rewrite_value_arm_op_armmv_nshift_ra(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let d = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        v.reset(OP_ARMMOV_WCONST)
        v.aux_int = int32_to_aux_int((c as int32) >> (d as uint64))
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armmv_nshift_r_areg cmd/compile/internal/ssa.rewriteValueARM_OpARMMVNshiftRAreg
function rewrite_value_arm_op_armmv_nshift_r_areg(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if v_1.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        if not (0 <= c and c < 32) {
            break
        }
        v.reset(OP_ARMMV_NSHIFT_RA)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armmv_nshift_rl cmd/compile/internal/ssa.rewriteValueARM_OpARMMVNshiftRL
function rewrite_value_arm_op_armmv_nshift_rl(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let d = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        v.reset(OP_ARMMOV_WCONST)
        v.aux_int = int32_to_aux_int(~(((c as uint32) >> (d as uint64)) as int32))
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armmv_nshift_r_lreg cmd/compile/internal/ssa.rewriteValueARM_OpARMMVNshiftRLreg
function rewrite_value_arm_op_armmv_nshift_r_lreg(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if v_1.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        if not (0 <= c and c < 32) {
            break
        }
        v.reset(OP_ARMMV_NSHIFT_RL)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armnegd cmd/compile/internal/ssa.rewriteValueARM_OpARMNEGD
function rewrite_value_arm_op_armnegd(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP_ARMMULD {
            break
        }
        let y = v_0.args[1]
        let x = v_0.args[0]
        if not (buildcfg::goarm.version >= 6) {
            break
        }
        v.reset(OP_ARMNMULD)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armnegf cmd/compile/internal/ssa.rewriteValueARM_OpARMNEGF
function rewrite_value_arm_op_armnegf(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP_ARMMULF {
            break
        }
        let y = v_0.args[1]
        let x = v_0.args[0]
        if not (buildcfg::goarm.version >= 6) {
            break
        }
        v.reset(OP_ARMNMULF)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armnmuld cmd/compile/internal/ssa.rewriteValueARM_OpARMNMULD
function rewrite_value_arm_op_armnmuld(mutable v: &Value) -> boolean {
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                if v_0.op != OP_ARMNEGD {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let x = v_0.args[0]
                let y = v_1
                v.reset(OP_ARMMULD)
                v.add_arg2(x, y)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    return false
}

//go:linkname rewrite_value_arm_op_armnmulf cmd/compile/internal/ssa.rewriteValueARM_OpARMNMULF
function rewrite_value_arm_op_armnmulf(mutable v: &Value) -> boolean {
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                if v_0.op != OP_ARMNEGF {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let x = v_0.args[0]
                let y = v_1
                v.reset(OP_ARMMULF)
                v.add_arg2(x, y)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    return false
}

//go:linkname rewrite_value_arm_op_arm_not_equal cmd/compile/internal/ssa.rewriteValueARM_OpARMNotEqual
function rewrite_value_arm_op_arm_not_equal(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP_ARM_FLAG_CONSTANT {
            break
        }
        let fc = aux_int_to_flag_constant(v_0.aux_int)
        v.reset(OP_ARMMOV_WCONST)
        v.aux_int = int32_to_aux_int(b2i32(fc.ne()))
        return true
    }
    loop {
        if v_0.op != OP_ARM_INVERT_FLAGS {
            break
        }
        let x = v_0.args[0]
        v.reset(OP_ARM_NOT_EQUAL)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armor cmd/compile/internal/ssa.rewriteValueARM_OpARMOR
function rewrite_value_arm_op_armor(mutable v: &Value) -> boolean {
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                if v_1.op != OP_ARMMOV_WCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int32(v_1.aux_int)
                v.reset(OP_ARMO_RCONST)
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
                if v_1.op != OP_ARMSL_LCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int32(v_1.aux_int)
                let y = v_1.args[0]
                v.reset(OP_ARMO_RSHIFT_LL)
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
                if v_1.op != OP_ARMSR_LCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int32(v_1.aux_int)
                let y = v_1.args[0]
                v.reset(OP_ARMO_RSHIFT_RL)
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
                if v_1.op != OP_ARMSR_ACONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int32(v_1.aux_int)
                let y = v_1.args[0]
                v.reset(OP_ARMO_RSHIFT_RA)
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
                if v_1.op != OP_ARMSLL {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let z = v_1.args[1]
                let y = v_1.args[0]
                v.reset(OP_ARMO_RSHIFT_L_LREG)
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
                let x = v_0
                if v_1.op != OP_ARMSRL {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let z = v_1.args[1]
                let y = v_1.args[0]
                v.reset(OP_ARMO_RSHIFT_R_LREG)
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
                let x = v_0
                if v_1.op != OP_ARMSRA {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let z = v_1.args[1]
                let y = v_1.args[0]
                v.reset(OP_ARMO_RSHIFT_R_AREG)
                v.add_arg3(x, y, z)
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

//go:linkname rewrite_value_arm_op_armo_rconst cmd/compile/internal/ssa.rewriteValueARM_OpARMORconst
function rewrite_value_arm_op_armo_rconst(mutable v: &Value) -> boolean {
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
        if not (c as int32 == -1) {
            break
        }
        v.reset(OP_ARMMOV_WCONST)
        v.aux_int = int32_to_aux_int(-1)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let d = aux_int_to_int32(v_0.aux_int)
        v.reset(OP_ARMMOV_WCONST)
        v.aux_int = int32_to_aux_int(c | d)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_ARMO_RCONST {
            break
        }
        let d = aux_int_to_int32(v_0.aux_int)
        let x = v_0.args[0]
        v.reset(OP_ARMO_RCONST)
        v.aux_int = int32_to_aux_int(c | d)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armo_rshift_ll cmd/compile/internal/ssa.rewriteValueARM_OpARMORshiftLL
function rewrite_value_arm_op_armo_rshift_ll(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let d = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        v.reset(OP_ARMO_RCONST)
        v.aux_int = int32_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSL_LCONST, x.type)
        v0.aux_int = int32_to_aux_int(d)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    loop {
        let d = aux_int_to_int32(v.aux_int)
        let x = v_0
        if v_1.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        v.reset(OP_ARMO_RCONST)
        v.aux_int = int32_to_aux_int(c << (d as uint64))
        v.add_arg(x)
        return true
    }
    loop {
        if v.type != typ.u_int16 or aux_int_to_int32(v.aux_int) != 8 or v_0.op != OP_ARMBFXU or v_0.type != typ.u_int16 or aux_int_to_int32(v_0.aux_int) != arm_bf_aux_int(8, 8) as int32 {
            break
        }
        let x = v_0.args[0]
        if x != v_1 {
            break
        }
        v.reset(OP_ARMREV16)
        v.add_arg(x)
        return true
    }
    loop {
        if v.type != typ.u_int16 or aux_int_to_int32(v.aux_int) != 8 or v_0.op != OP_ARMSR_LCONST or v_0.type != typ.u_int16 or aux_int_to_int32(v_0.aux_int) != 24 {
            break
        }
        let v_0_0 = v_0.args[0]
        if v_0_0.op != OP_ARMSL_LCONST or aux_int_to_int32(v_0_0.aux_int) != 16 {
            break
        }
        let x = v_0_0.args[0]
        if x != v_1 or not (buildcfg::goarm.version >= 6) {
            break
        }
        v.reset(OP_ARMREV16)
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        let y = v_0
        if y.op != OP_ARMSL_LCONST or aux_int_to_int32(y.aux_int) != c {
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

//go:linkname rewrite_value_arm_op_armo_rshift_l_lreg cmd/compile/internal/ssa.rewriteValueARM_OpARMORshiftLLreg
function rewrite_value_arm_op_armo_rshift_l_lreg(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        let y = v_2
        v.reset(OP_ARMO_RCONST)
        v.aux_int = int32_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSLL, x.type)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if v_2.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_2.aux_int)
        if not (0 <= c and c < 32) {
            break
        }
        v.reset(OP_ARMO_RSHIFT_LL)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armo_rshift_ra cmd/compile/internal/ssa.rewriteValueARM_OpARMORshiftRA
function rewrite_value_arm_op_armo_rshift_ra(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let d = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        v.reset(OP_ARMO_RCONST)
        v.aux_int = int32_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSR_ACONST, x.type)
        v0.aux_int = int32_to_aux_int(d)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    loop {
        let d = aux_int_to_int32(v.aux_int)
        let x = v_0
        if v_1.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        v.reset(OP_ARMO_RCONST)
        v.aux_int = int32_to_aux_int(c >> (d as uint64))
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        let y = v_0
        if y.op != OP_ARMSR_ACONST or aux_int_to_int32(y.aux_int) != c {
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

//go:linkname rewrite_value_arm_op_armo_rshift_r_areg cmd/compile/internal/ssa.rewriteValueARM_OpARMORshiftRAreg
function rewrite_value_arm_op_armo_rshift_r_areg(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        let y = v_2
        v.reset(OP_ARMO_RCONST)
        v.aux_int = int32_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSRA, x.type)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if v_2.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_2.aux_int)
        if not (0 <= c and c < 32) {
            break
        }
        v.reset(OP_ARMO_RSHIFT_RA)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armo_rshift_rl cmd/compile/internal/ssa.rewriteValueARM_OpARMORshiftRL
function rewrite_value_arm_op_armo_rshift_rl(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let d = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        v.reset(OP_ARMO_RCONST)
        v.aux_int = int32_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSR_LCONST, x.type)
        v0.aux_int = int32_to_aux_int(d)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    loop {
        let d = aux_int_to_int32(v.aux_int)
        let x = v_0
        if v_1.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        v.reset(OP_ARMO_RCONST)
        v.aux_int = int32_to_aux_int(((c as uint32) >> (d as uint64)) as int32)
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        let y = v_0
        if y.op != OP_ARMSR_LCONST or aux_int_to_int32(y.aux_int) != c {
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

//go:linkname rewrite_value_arm_op_armo_rshift_r_lreg cmd/compile/internal/ssa.rewriteValueARM_OpARMORshiftRLreg
function rewrite_value_arm_op_armo_rshift_r_lreg(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        let y = v_2
        v.reset(OP_ARMO_RCONST)
        v.aux_int = int32_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSRL, x.type)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if v_2.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_2.aux_int)
        if not (0 <= c and c < 32) {
            break
        }
        v.reset(OP_ARMO_RSHIFT_RL)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armrsb cmd/compile/internal/ssa.rewriteValueARM_OpARMRSB
function rewrite_value_arm_op_armrsb(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        v.reset(OP_ARMSU_BCONST)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        v.reset(OP_ARMRS_BCONST)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_ARMSL_LCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        let y = v_1.args[0]
        v.reset(OP_ARMRS_BSHIFT_LL)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg2(x, y)
        return true
    }
    loop {
        if v_0.op != OP_ARMSL_LCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let y = v_0.args[0]
        let x = v_1
        v.reset(OP_ARMSU_BSHIFT_LL)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_ARMSR_LCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        let y = v_1.args[0]
        v.reset(OP_ARMRS_BSHIFT_RL)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg2(x, y)
        return true
    }
    loop {
        if v_0.op != OP_ARMSR_LCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let y = v_0.args[0]
        let x = v_1
        v.reset(OP_ARMSU_BSHIFT_RL)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_ARMSR_ACONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        let y = v_1.args[0]
        v.reset(OP_ARMRS_BSHIFT_RA)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg2(x, y)
        return true
    }
    loop {
        if v_0.op != OP_ARMSR_ACONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let y = v_0.args[0]
        let x = v_1
        v.reset(OP_ARMSU_BSHIFT_RA)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_ARMSLL {
            break
        }
        let z = v_1.args[1]
        let y = v_1.args[0]
        v.reset(OP_ARMRS_BSHIFT_L_LREG)
        v.add_arg3(x, y, z)
        return true
    }
    loop {
        if v_0.op != OP_ARMSLL {
            break
        }
        let z = v_0.args[1]
        let y = v_0.args[0]
        let x = v_1
        v.reset(OP_ARMSU_BSHIFT_L_LREG)
        v.add_arg3(x, y, z)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_ARMSRL {
            break
        }
        let z = v_1.args[1]
        let y = v_1.args[0]
        v.reset(OP_ARMRS_BSHIFT_R_LREG)
        v.add_arg3(x, y, z)
        return true
    }
    loop {
        if v_0.op != OP_ARMSRL {
            break
        }
        let z = v_0.args[1]
        let y = v_0.args[0]
        let x = v_1
        v.reset(OP_ARMSU_BSHIFT_R_LREG)
        v.add_arg3(x, y, z)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_ARMSRA {
            break
        }
        let z = v_1.args[1]
        let y = v_1.args[0]
        v.reset(OP_ARMRS_BSHIFT_R_AREG)
        v.add_arg3(x, y, z)
        return true
    }
    loop {
        if v_0.op != OP_ARMSRA {
            break
        }
        let z = v_0.args[1]
        let y = v_0.args[0]
        let x = v_1
        v.reset(OP_ARMSU_BSHIFT_R_AREG)
        v.add_arg3(x, y, z)
        return true
    }
    loop {
        let x = v_0
        if x != v_1 {
            break
        }
        v.reset(OP_ARMMOV_WCONST)
        v.aux_int = int32_to_aux_int(0)
        return true
    }
    loop {
        if v_0.op != OP_ARMMUL {
            break
        }
        let y = v_0.args[1]
        let x = v_0.args[0]
        let a = v_1
        if not (buildcfg::goarm.version == 7) {
            break
        }
        v.reset(OP_ARMMULS)
        v.add_arg3(x, y, a)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armrsb_sshift_ll cmd/compile/internal/ssa.rewriteValueARM_OpARMRSBSshiftLL
function rewrite_value_arm_op_armrsb_sshift_ll(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let d = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        v.reset(OP_ARMSUB_SCONST)
        v.aux_int = int32_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSL_LCONST, x.type)
        v0.aux_int = int32_to_aux_int(d)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    loop {
        let d = aux_int_to_int32(v.aux_int)
        let x = v_0
        if v_1.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        v.reset(OP_ARMRSB_SCONST)
        v.aux_int = int32_to_aux_int(c << (d as uint64))
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armrsb_sshift_l_lreg cmd/compile/internal/ssa.rewriteValueARM_OpARMRSBSshiftLLreg
function rewrite_value_arm_op_armrsb_sshift_l_lreg(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        let y = v_2
        v.reset(OP_ARMSUB_SCONST)
        v.aux_int = int32_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSLL, x.type)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if v_2.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_2.aux_int)
        if not (0 <= c and c < 32) {
            break
        }
        v.reset(OP_ARMRSB_SSHIFT_LL)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armrsb_sshift_ra cmd/compile/internal/ssa.rewriteValueARM_OpARMRSBSshiftRA
function rewrite_value_arm_op_armrsb_sshift_ra(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let d = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        v.reset(OP_ARMSUB_SCONST)
        v.aux_int = int32_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSR_ACONST, x.type)
        v0.aux_int = int32_to_aux_int(d)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    loop {
        let d = aux_int_to_int32(v.aux_int)
        let x = v_0
        if v_1.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        v.reset(OP_ARMRSB_SCONST)
        v.aux_int = int32_to_aux_int(c >> (d as uint64))
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armrsb_sshift_r_areg cmd/compile/internal/ssa.rewriteValueARM_OpARMRSBSshiftRAreg
function rewrite_value_arm_op_armrsb_sshift_r_areg(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        let y = v_2
        v.reset(OP_ARMSUB_SCONST)
        v.aux_int = int32_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSRA, x.type)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if v_2.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_2.aux_int)
        if not (0 <= c and c < 32) {
            break
        }
        v.reset(OP_ARMRSB_SSHIFT_RA)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armrsb_sshift_rl cmd/compile/internal/ssa.rewriteValueARM_OpARMRSBSshiftRL
function rewrite_value_arm_op_armrsb_sshift_rl(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let d = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        v.reset(OP_ARMSUB_SCONST)
        v.aux_int = int32_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSR_LCONST, x.type)
        v0.aux_int = int32_to_aux_int(d)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    loop {
        let d = aux_int_to_int32(v.aux_int)
        let x = v_0
        if v_1.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        v.reset(OP_ARMRSB_SCONST)
        v.aux_int = int32_to_aux_int(((c as uint32) >> (d as uint64)) as int32)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armrsb_sshift_r_lreg cmd/compile/internal/ssa.rewriteValueARM_OpARMRSBSshiftRLreg
function rewrite_value_arm_op_armrsb_sshift_r_lreg(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        let y = v_2
        v.reset(OP_ARMSUB_SCONST)
        v.aux_int = int32_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSRL, x.type)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if v_2.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_2.aux_int)
        if not (0 <= c and c < 32) {
            break
        }
        v.reset(OP_ARMRSB_SSHIFT_RL)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armrs_bconst cmd/compile/internal/ssa.rewriteValueARM_OpARMRSBconst
function rewrite_value_arm_op_armrs_bconst(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let d = aux_int_to_int32(v_0.aux_int)
        v.reset(OP_ARMMOV_WCONST)
        v.aux_int = int32_to_aux_int(c - d)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_ARMRS_BCONST {
            break
        }
        let d = aux_int_to_int32(v_0.aux_int)
        let x = v_0.args[0]
        v.reset(OP_ARMAD_DCONST)
        v.aux_int = int32_to_aux_int(c - d)
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_ARMAD_DCONST {
            break
        }
        let d = aux_int_to_int32(v_0.aux_int)
        let x = v_0.args[0]
        v.reset(OP_ARMRS_BCONST)
        v.aux_int = int32_to_aux_int(c - d)
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_ARMSU_BCONST {
            break
        }
        let d = aux_int_to_int32(v_0.aux_int)
        let x = v_0.args[0]
        v.reset(OP_ARMRS_BCONST)
        v.aux_int = int32_to_aux_int(c + d)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armrs_bshift_ll cmd/compile/internal/ssa.rewriteValueARM_OpARMRSBshiftLL
function rewrite_value_arm_op_armrs_bshift_ll(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let d = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        v.reset(OP_ARMSU_BCONST)
        v.aux_int = int32_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSL_LCONST, x.type)
        v0.aux_int = int32_to_aux_int(d)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    loop {
        let d = aux_int_to_int32(v.aux_int)
        let x = v_0
        if v_1.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        v.reset(OP_ARMRS_BCONST)
        v.aux_int = int32_to_aux_int(c << (d as uint64))
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_ARMSL_LCONST or aux_int_to_int32(v_0.aux_int) != c {
            break
        }
        let x = v_0.args[0]
        if x != v_1 {
            break
        }
        v.reset(OP_ARMMOV_WCONST)
        v.aux_int = int32_to_aux_int(0)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armrs_bshift_l_lreg cmd/compile/internal/ssa.rewriteValueARM_OpARMRSBshiftLLreg
function rewrite_value_arm_op_armrs_bshift_l_lreg(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        let y = v_2
        v.reset(OP_ARMSU_BCONST)
        v.aux_int = int32_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSLL, x.type)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if v_2.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_2.aux_int)
        if not (0 <= c and c < 32) {
            break
        }
        v.reset(OP_ARMRS_BSHIFT_LL)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armrs_bshift_ra cmd/compile/internal/ssa.rewriteValueARM_OpARMRSBshiftRA
function rewrite_value_arm_op_armrs_bshift_ra(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let d = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        v.reset(OP_ARMSU_BCONST)
        v.aux_int = int32_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSR_ACONST, x.type)
        v0.aux_int = int32_to_aux_int(d)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    loop {
        let d = aux_int_to_int32(v.aux_int)
        let x = v_0
        if v_1.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        v.reset(OP_ARMRS_BCONST)
        v.aux_int = int32_to_aux_int(c >> (d as uint64))
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_ARMSR_ACONST or aux_int_to_int32(v_0.aux_int) != c {
            break
        }
        let x = v_0.args[0]
        if x != v_1 {
            break
        }
        v.reset(OP_ARMMOV_WCONST)
        v.aux_int = int32_to_aux_int(0)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armrs_bshift_r_areg cmd/compile/internal/ssa.rewriteValueARM_OpARMRSBshiftRAreg
function rewrite_value_arm_op_armrs_bshift_r_areg(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        let y = v_2
        v.reset(OP_ARMSU_BCONST)
        v.aux_int = int32_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSRA, x.type)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if v_2.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_2.aux_int)
        if not (0 <= c and c < 32) {
            break
        }
        v.reset(OP_ARMRS_BSHIFT_RA)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armrs_bshift_rl cmd/compile/internal/ssa.rewriteValueARM_OpARMRSBshiftRL
function rewrite_value_arm_op_armrs_bshift_rl(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let d = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        v.reset(OP_ARMSU_BCONST)
        v.aux_int = int32_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSR_LCONST, x.type)
        v0.aux_int = int32_to_aux_int(d)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    loop {
        let d = aux_int_to_int32(v.aux_int)
        let x = v_0
        if v_1.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        v.reset(OP_ARMRS_BCONST)
        v.aux_int = int32_to_aux_int(((c as uint32) >> (d as uint64)) as int32)
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_ARMSR_LCONST or aux_int_to_int32(v_0.aux_int) != c {
            break
        }
        let x = v_0.args[0]
        if x != v_1 {
            break
        }
        v.reset(OP_ARMMOV_WCONST)
        v.aux_int = int32_to_aux_int(0)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armrs_bshift_r_lreg cmd/compile/internal/ssa.rewriteValueARM_OpARMRSBshiftRLreg
function rewrite_value_arm_op_armrs_bshift_r_lreg(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        let y = v_2
        v.reset(OP_ARMSU_BCONST)
        v.aux_int = int32_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSRL, x.type)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if v_2.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_2.aux_int)
        if not (0 <= c and c < 32) {
            break
        }
        v.reset(OP_ARMRS_BSHIFT_RL)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armrs_cconst cmd/compile/internal/ssa.rewriteValueARM_OpARMRSCconst
function rewrite_value_arm_op_armrs_cconst(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_ARMAD_DCONST {
            break
        }
        let d = aux_int_to_int32(v_0.aux_int)
        let x = v_0.args[0]
        let flags = v_1
        v.reset(OP_ARMRS_CCONST)
        v.aux_int = int32_to_aux_int(c - d)
        v.add_arg2(x, flags)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_ARMSU_BCONST {
            break
        }
        let d = aux_int_to_int32(v_0.aux_int)
        let x = v_0.args[0]
        let flags = v_1
        v.reset(OP_ARMRS_CCONST)
        v.aux_int = int32_to_aux_int(c + d)
        v.add_arg2(x, flags)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armrs_cshift_ll cmd/compile/internal/ssa.rewriteValueARM_OpARMRSCshiftLL
function rewrite_value_arm_op_armrs_cshift_ll(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let d = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        let flags = v_2
        v.reset(OP_ARMSB_CCONST)
        v.aux_int = int32_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSL_LCONST, x.type)
        v0.aux_int = int32_to_aux_int(d)
        v0.add_arg(x)
        v.add_arg2(v0, flags)
        return true
    }
    loop {
        let d = aux_int_to_int32(v.aux_int)
        let x = v_0
        if v_1.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        let flags = v_2
        v.reset(OP_ARMRS_CCONST)
        v.aux_int = int32_to_aux_int(c << (d as uint64))
        v.add_arg2(x, flags)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armrs_cshift_l_lreg cmd/compile/internal/ssa.rewriteValueARM_OpARMRSCshiftLLreg
function rewrite_value_arm_op_armrs_cshift_l_lreg(mutable v: &Value) -> boolean {
    let v_3 = v.args[3]
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        let y = v_2
        let flags = v_3
        v.reset(OP_ARMSB_CCONST)
        v.aux_int = int32_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSLL, x.type)
        v0.add_arg2(x, y)
        v.add_arg2(v0, flags)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if v_2.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_2.aux_int)
        let flags = v_3
        if not (0 <= c and c < 32) {
            break
        }
        v.reset(OP_ARMRS_CSHIFT_LL)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg3(x, y, flags)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armrs_cshift_ra cmd/compile/internal/ssa.rewriteValueARM_OpARMRSCshiftRA
function rewrite_value_arm_op_armrs_cshift_ra(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let d = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        let flags = v_2
        v.reset(OP_ARMSB_CCONST)
        v.aux_int = int32_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSR_ACONST, x.type)
        v0.aux_int = int32_to_aux_int(d)
        v0.add_arg(x)
        v.add_arg2(v0, flags)
        return true
    }
    loop {
        let d = aux_int_to_int32(v.aux_int)
        let x = v_0
        if v_1.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        let flags = v_2
        v.reset(OP_ARMRS_CCONST)
        v.aux_int = int32_to_aux_int(c >> (d as uint64))
        v.add_arg2(x, flags)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armrs_cshift_r_areg cmd/compile/internal/ssa.rewriteValueARM_OpARMRSCshiftRAreg
function rewrite_value_arm_op_armrs_cshift_r_areg(mutable v: &Value) -> boolean {
    let v_3 = v.args[3]
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        let y = v_2
        let flags = v_3
        v.reset(OP_ARMSB_CCONST)
        v.aux_int = int32_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSRA, x.type)
        v0.add_arg2(x, y)
        v.add_arg2(v0, flags)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if v_2.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_2.aux_int)
        let flags = v_3
        if not (0 <= c and c < 32) {
            break
        }
        v.reset(OP_ARMRS_CSHIFT_RA)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg3(x, y, flags)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armrs_cshift_rl cmd/compile/internal/ssa.rewriteValueARM_OpARMRSCshiftRL
function rewrite_value_arm_op_armrs_cshift_rl(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let d = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        let flags = v_2
        v.reset(OP_ARMSB_CCONST)
        v.aux_int = int32_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSR_LCONST, x.type)
        v0.aux_int = int32_to_aux_int(d)
        v0.add_arg(x)
        v.add_arg2(v0, flags)
        return true
    }
    loop {
        let d = aux_int_to_int32(v.aux_int)
        let x = v_0
        if v_1.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        let flags = v_2
        v.reset(OP_ARMRS_CCONST)
        v.aux_int = int32_to_aux_int(((c as uint32) >> (d as uint64)) as int32)
        v.add_arg2(x, flags)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armrs_cshift_r_lreg cmd/compile/internal/ssa.rewriteValueARM_OpARMRSCshiftRLreg
function rewrite_value_arm_op_armrs_cshift_r_lreg(mutable v: &Value) -> boolean {
    let v_3 = v.args[3]
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        let y = v_2
        let flags = v_3
        v.reset(OP_ARMSB_CCONST)
        v.aux_int = int32_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSRL, x.type)
        v0.add_arg2(x, y)
        v.add_arg2(v0, flags)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if v_2.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_2.aux_int)
        let flags = v_3
        if not (0 <= c and c < 32) {
            break
        }
        v.reset(OP_ARMRS_CSHIFT_RL)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg3(x, y, flags)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armsbc cmd/compile/internal/ssa.rewriteValueARM_OpARMSBC
function rewrite_value_arm_op_armsbc(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        let flags = v_2
        v.reset(OP_ARMRS_CCONST)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg2(x, flags)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        let flags = v_2
        v.reset(OP_ARMSB_CCONST)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg2(x, flags)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_ARMSL_LCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        let y = v_1.args[0]
        let flags = v_2
        v.reset(OP_ARMSB_CSHIFT_LL)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg3(x, y, flags)
        return true
    }
    loop {
        if v_0.op != OP_ARMSL_LCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let y = v_0.args[0]
        let x = v_1
        let flags = v_2
        v.reset(OP_ARMRS_CSHIFT_LL)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg3(x, y, flags)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_ARMSR_LCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        let y = v_1.args[0]
        let flags = v_2
        v.reset(OP_ARMSB_CSHIFT_RL)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg3(x, y, flags)
        return true
    }
    loop {
        if v_0.op != OP_ARMSR_LCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let y = v_0.args[0]
        let x = v_1
        let flags = v_2
        v.reset(OP_ARMRS_CSHIFT_RL)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg3(x, y, flags)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_ARMSR_ACONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        let y = v_1.args[0]
        let flags = v_2
        v.reset(OP_ARMSB_CSHIFT_RA)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg3(x, y, flags)
        return true
    }
    loop {
        if v_0.op != OP_ARMSR_ACONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let y = v_0.args[0]
        let x = v_1
        let flags = v_2
        v.reset(OP_ARMRS_CSHIFT_RA)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg3(x, y, flags)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_ARMSLL {
            break
        }
        let z = v_1.args[1]
        let y = v_1.args[0]
        let flags = v_2
        v.reset(OP_ARMSB_CSHIFT_L_LREG)
        v.add_arg4(x, y, z, flags)
        return true
    }
    loop {
        if v_0.op != OP_ARMSLL {
            break
        }
        let z = v_0.args[1]
        let y = v_0.args[0]
        let x = v_1
        let flags = v_2
        v.reset(OP_ARMRS_CSHIFT_L_LREG)
        v.add_arg4(x, y, z, flags)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_ARMSRL {
            break
        }
        let z = v_1.args[1]
        let y = v_1.args[0]
        let flags = v_2
        v.reset(OP_ARMSB_CSHIFT_R_LREG)
        v.add_arg4(x, y, z, flags)
        return true
    }
    loop {
        if v_0.op != OP_ARMSRL {
            break
        }
        let z = v_0.args[1]
        let y = v_0.args[0]
        let x = v_1
        let flags = v_2
        v.reset(OP_ARMRS_CSHIFT_R_LREG)
        v.add_arg4(x, y, z, flags)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_ARMSRA {
            break
        }
        let z = v_1.args[1]
        let y = v_1.args[0]
        let flags = v_2
        v.reset(OP_ARMSB_CSHIFT_R_AREG)
        v.add_arg4(x, y, z, flags)
        return true
    }
    loop {
        if v_0.op != OP_ARMSRA {
            break
        }
        let z = v_0.args[1]
        let y = v_0.args[0]
        let x = v_1
        let flags = v_2
        v.reset(OP_ARMRS_CSHIFT_R_AREG)
        v.add_arg4(x, y, z, flags)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armsb_cconst cmd/compile/internal/ssa.rewriteValueARM_OpARMSBCconst
function rewrite_value_arm_op_armsb_cconst(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_ARMAD_DCONST {
            break
        }
        let d = aux_int_to_int32(v_0.aux_int)
        let x = v_0.args[0]
        let flags = v_1
        v.reset(OP_ARMSB_CCONST)
        v.aux_int = int32_to_aux_int(c - d)
        v.add_arg2(x, flags)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_ARMSU_BCONST {
            break
        }
        let d = aux_int_to_int32(v_0.aux_int)
        let x = v_0.args[0]
        let flags = v_1
        v.reset(OP_ARMSB_CCONST)
        v.aux_int = int32_to_aux_int(c + d)
        v.add_arg2(x, flags)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armsb_cshift_ll cmd/compile/internal/ssa.rewriteValueARM_OpARMSBCshiftLL
function rewrite_value_arm_op_armsb_cshift_ll(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let d = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        let flags = v_2
        v.reset(OP_ARMRS_CCONST)
        v.aux_int = int32_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSL_LCONST, x.type)
        v0.aux_int = int32_to_aux_int(d)
        v0.add_arg(x)
        v.add_arg2(v0, flags)
        return true
    }
    loop {
        let d = aux_int_to_int32(v.aux_int)
        let x = v_0
        if v_1.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        let flags = v_2
        v.reset(OP_ARMSB_CCONST)
        v.aux_int = int32_to_aux_int(c << (d as uint64))
        v.add_arg2(x, flags)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armsb_cshift_l_lreg cmd/compile/internal/ssa.rewriteValueARM_OpARMSBCshiftLLreg
function rewrite_value_arm_op_armsb_cshift_l_lreg(mutable v: &Value) -> boolean {
    let v_3 = v.args[3]
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        let y = v_2
        let flags = v_3
        v.reset(OP_ARMRS_CCONST)
        v.aux_int = int32_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSLL, x.type)
        v0.add_arg2(x, y)
        v.add_arg2(v0, flags)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if v_2.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_2.aux_int)
        let flags = v_3
        if not (0 <= c and c < 32) {
            break
        }
        v.reset(OP_ARMSB_CSHIFT_LL)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg3(x, y, flags)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armsb_cshift_ra cmd/compile/internal/ssa.rewriteValueARM_OpARMSBCshiftRA
function rewrite_value_arm_op_armsb_cshift_ra(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let d = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        let flags = v_2
        v.reset(OP_ARMRS_CCONST)
        v.aux_int = int32_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSR_ACONST, x.type)
        v0.aux_int = int32_to_aux_int(d)
        v0.add_arg(x)
        v.add_arg2(v0, flags)
        return true
    }
    loop {
        let d = aux_int_to_int32(v.aux_int)
        let x = v_0
        if v_1.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        let flags = v_2
        v.reset(OP_ARMSB_CCONST)
        v.aux_int = int32_to_aux_int(c >> (d as uint64))
        v.add_arg2(x, flags)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armsb_cshift_r_areg cmd/compile/internal/ssa.rewriteValueARM_OpARMSBCshiftRAreg
function rewrite_value_arm_op_armsb_cshift_r_areg(mutable v: &Value) -> boolean {
    let v_3 = v.args[3]
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        let y = v_2
        let flags = v_3
        v.reset(OP_ARMRS_CCONST)
        v.aux_int = int32_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSRA, x.type)
        v0.add_arg2(x, y)
        v.add_arg2(v0, flags)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if v_2.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_2.aux_int)
        let flags = v_3
        if not (0 <= c and c < 32) {
            break
        }
        v.reset(OP_ARMSB_CSHIFT_RA)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg3(x, y, flags)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armsb_cshift_rl cmd/compile/internal/ssa.rewriteValueARM_OpARMSBCshiftRL
function rewrite_value_arm_op_armsb_cshift_rl(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let d = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        let flags = v_2
        v.reset(OP_ARMRS_CCONST)
        v.aux_int = int32_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSR_LCONST, x.type)
        v0.aux_int = int32_to_aux_int(d)
        v0.add_arg(x)
        v.add_arg2(v0, flags)
        return true
    }
    loop {
        let d = aux_int_to_int32(v.aux_int)
        let x = v_0
        if v_1.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        let flags = v_2
        v.reset(OP_ARMSB_CCONST)
        v.aux_int = int32_to_aux_int(((c as uint32) >> (d as uint64)) as int32)
        v.add_arg2(x, flags)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armsb_cshift_r_lreg cmd/compile/internal/ssa.rewriteValueARM_OpARMSBCshiftRLreg
function rewrite_value_arm_op_armsb_cshift_r_lreg(mutable v: &Value) -> boolean {
    let v_3 = v.args[3]
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        let y = v_2
        let flags = v_3
        v.reset(OP_ARMRS_CCONST)
        v.aux_int = int32_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSRL, x.type)
        v0.add_arg2(x, y)
        v.add_arg2(v0, flags)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if v_2.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_2.aux_int)
        let flags = v_3
        if not (0 <= c and c < 32) {
            break
        }
        v.reset(OP_ARMSB_CSHIFT_RL)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg3(x, y, flags)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armsll cmd/compile/internal/ssa.rewriteValueARM_OpARMSLL
function rewrite_value_arm_op_armsll(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if v_1.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        if not (0 <= c and c < 32) {
            break
        }
        v.reset(OP_ARMSL_LCONST)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armsl_lconst cmd/compile/internal/ssa.rewriteValueARM_OpARMSLLconst
function rewrite_value_arm_op_armsl_lconst(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let d = aux_int_to_int32(v_0.aux_int)
        v.reset(OP_ARMMOV_WCONST)
        v.aux_int = int32_to_aux_int(d << (c as uint64))
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armsra cmd/compile/internal/ssa.rewriteValueARM_OpARMSRA
function rewrite_value_arm_op_armsra(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if v_1.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        if not (0 <= c and c < 32) {
            break
        }
        v.reset(OP_ARMSR_ACONST)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armsr_acond cmd/compile/internal/ssa.rewriteValueARM_OpARMSRAcond
function rewrite_value_arm_op_armsr_acond(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if v_2.op != OP_ARM_FLAG_CONSTANT {
            break
        }
        let fc = aux_int_to_flag_constant(v_2.aux_int)
        if not fc.uge() {
            break
        }
        v.reset(OP_ARMSR_ACONST)
        v.aux_int = int32_to_aux_int(31)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if v_2.op != OP_ARM_FLAG_CONSTANT {
            break
        }
        let fc = aux_int_to_flag_constant(v_2.aux_int)
        if not fc.ult() {
            break
        }
        v.reset(OP_ARMSRA)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armsr_aconst cmd/compile/internal/ssa.rewriteValueARM_OpARMSRAconst
function rewrite_value_arm_op_armsr_aconst(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let d = aux_int_to_int32(v_0.aux_int)
        v.reset(OP_ARMMOV_WCONST)
        v.aux_int = int32_to_aux_int(d >> (c as uint64))
        return true
    }
    loop {
        let d = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_ARMSL_LCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_0.args[0]
        if not (buildcfg::goarm.version == 7 and d as uint64 >= c as uint64 and d as uint64 <= 31) {
            break
        }
        v.reset(OP_ARMBFX)
        v.aux_int = int32_to_aux_int((d - c) | ((32 - d) << 8))
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armsrl cmd/compile/internal/ssa.rewriteValueARM_OpARMSRL
function rewrite_value_arm_op_armsrl(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if v_1.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        if not (0 <= c and c < 32) {
            break
        }
        v.reset(OP_ARMSR_LCONST)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armsr_lconst cmd/compile/internal/ssa.rewriteValueARM_OpARMSRLconst
function rewrite_value_arm_op_armsr_lconst(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let d = aux_int_to_int32(v_0.aux_int)
        v.reset(OP_ARMMOV_WCONST)
        v.aux_int = int32_to_aux_int(((d as uint32) >> (c as uint64)) as int32)
        return true
    }
    loop {
        let d = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_ARMSL_LCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_0.args[0]
        if not (buildcfg::goarm.version == 7 and d as uint64 >= c as uint64 and d as uint64 <= 31) {
            break
        }
        v.reset(OP_ARMBFXU)
        v.aux_int = int32_to_aux_int((d - c) | ((32 - d) << 8))
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armsrr cmd/compile/internal/ssa.rewriteValueARM_OpARMSRR
function rewrite_value_arm_op_armsrr(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if v_1.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        v.reset(OP_ARMSR_RCONST)
        v.aux_int = int32_to_aux_int(c & 31)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armsub cmd/compile/internal/ssa.rewriteValueARM_OpARMSUB
function rewrite_value_arm_op_armsub(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        v.reset(OP_ARMRS_BCONST)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        v.reset(OP_ARMSU_BCONST)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_ARMSL_LCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        let y = v_1.args[0]
        v.reset(OP_ARMSU_BSHIFT_LL)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg2(x, y)
        return true
    }
    loop {
        if v_0.op != OP_ARMSL_LCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let y = v_0.args[0]
        let x = v_1
        v.reset(OP_ARMRS_BSHIFT_LL)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_ARMSR_LCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        let y = v_1.args[0]
        v.reset(OP_ARMSU_BSHIFT_RL)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg2(x, y)
        return true
    }
    loop {
        if v_0.op != OP_ARMSR_LCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let y = v_0.args[0]
        let x = v_1
        v.reset(OP_ARMRS_BSHIFT_RL)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_ARMSR_ACONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        let y = v_1.args[0]
        v.reset(OP_ARMSU_BSHIFT_RA)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg2(x, y)
        return true
    }
    loop {
        if v_0.op != OP_ARMSR_ACONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let y = v_0.args[0]
        let x = v_1
        v.reset(OP_ARMRS_BSHIFT_RA)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_ARMSLL {
            break
        }
        let z = v_1.args[1]
        let y = v_1.args[0]
        v.reset(OP_ARMSU_BSHIFT_L_LREG)
        v.add_arg3(x, y, z)
        return true
    }
    loop {
        if v_0.op != OP_ARMSLL {
            break
        }
        let z = v_0.args[1]
        let y = v_0.args[0]
        let x = v_1
        v.reset(OP_ARMRS_BSHIFT_L_LREG)
        v.add_arg3(x, y, z)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_ARMSRL {
            break
        }
        let z = v_1.args[1]
        let y = v_1.args[0]
        v.reset(OP_ARMSU_BSHIFT_R_LREG)
        v.add_arg3(x, y, z)
        return true
    }
    loop {
        if v_0.op != OP_ARMSRL {
            break
        }
        let z = v_0.args[1]
        let y = v_0.args[0]
        let x = v_1
        v.reset(OP_ARMRS_BSHIFT_R_LREG)
        v.add_arg3(x, y, z)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_ARMSRA {
            break
        }
        let z = v_1.args[1]
        let y = v_1.args[0]
        v.reset(OP_ARMSU_BSHIFT_R_AREG)
        v.add_arg3(x, y, z)
        return true
    }
    loop {
        if v_0.op != OP_ARMSRA {
            break
        }
        let z = v_0.args[1]
        let y = v_0.args[0]
        let x = v_1
        v.reset(OP_ARMRS_BSHIFT_R_AREG)
        v.add_arg3(x, y, z)
        return true
    }
    loop {
        let x = v_0
        if x != v_1 {
            break
        }
        v.reset(OP_ARMMOV_WCONST)
        v.aux_int = int32_to_aux_int(0)
        return true
    }
    loop {
        let a = v_0
        if v_1.op != OP_ARMMUL {
            break
        }
        let y = v_1.args[1]
        let x = v_1.args[0]
        if not (buildcfg::goarm.version == 7) {
            break
        }
        v.reset(OP_ARMMULS)
        v.add_arg3(x, y, a)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armsubd cmd/compile/internal/ssa.rewriteValueARM_OpARMSUBD
function rewrite_value_arm_op_armsubd(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let a = v_0
        if v_1.op != OP_ARMMULD {
            break
        }
        let y = v_1.args[1]
        let x = v_1.args[0]
        if not (a.uses == 1 and buildcfg::goarm.version >= 6) {
            break
        }
        v.reset(OP_ARMMULSD)
        v.add_arg3(a, x, y)
        return true
    }
    loop {
        let a = v_0
        if v_1.op != OP_ARMNMULD {
            break
        }
        let y = v_1.args[1]
        let x = v_1.args[0]
        if not (a.uses == 1 and buildcfg::goarm.version >= 6) {
            break
        }
        v.reset(OP_ARMMULAD)
        v.add_arg3(a, x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armsubf cmd/compile/internal/ssa.rewriteValueARM_OpARMSUBF
function rewrite_value_arm_op_armsubf(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let a = v_0
        if v_1.op != OP_ARMMULF {
            break
        }
        let y = v_1.args[1]
        let x = v_1.args[0]
        if not (a.uses == 1 and buildcfg::goarm.version >= 6) {
            break
        }
        v.reset(OP_ARMMULSF)
        v.add_arg3(a, x, y)
        return true
    }
    loop {
        let a = v_0
        if v_1.op != OP_ARMNMULF {
            break
        }
        let y = v_1.args[1]
        let x = v_1.args[0]
        if not (a.uses == 1 and buildcfg::goarm.version >= 6) {
            break
        }
        v.reset(OP_ARMMULAF)
        v.add_arg3(a, x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armsubs cmd/compile/internal/ssa.rewriteValueARM_OpARMSUBS
function rewrite_value_arm_op_armsubs(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if v_1.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        v.reset(OP_ARMSUB_SCONST)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_ARMSL_LCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        let y = v_1.args[0]
        v.reset(OP_ARMSUB_SSHIFT_LL)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg2(x, y)
        return true
    }
    loop {
        if v_0.op != OP_ARMSL_LCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let y = v_0.args[0]
        let x = v_1
        v.reset(OP_ARMRSB_SSHIFT_LL)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_ARMSR_LCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        let y = v_1.args[0]
        v.reset(OP_ARMSUB_SSHIFT_RL)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg2(x, y)
        return true
    }
    loop {
        if v_0.op != OP_ARMSR_LCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let y = v_0.args[0]
        let x = v_1
        v.reset(OP_ARMRSB_SSHIFT_RL)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_ARMSR_ACONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        let y = v_1.args[0]
        v.reset(OP_ARMSUB_SSHIFT_RA)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg2(x, y)
        return true
    }
    loop {
        if v_0.op != OP_ARMSR_ACONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let y = v_0.args[0]
        let x = v_1
        v.reset(OP_ARMRSB_SSHIFT_RA)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_ARMSLL {
            break
        }
        let z = v_1.args[1]
        let y = v_1.args[0]
        v.reset(OP_ARMSUB_SSHIFT_L_LREG)
        v.add_arg3(x, y, z)
        return true
    }
    loop {
        if v_0.op != OP_ARMSLL {
            break
        }
        let z = v_0.args[1]
        let y = v_0.args[0]
        let x = v_1
        v.reset(OP_ARMRSB_SSHIFT_L_LREG)
        v.add_arg3(x, y, z)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_ARMSRL {
            break
        }
        let z = v_1.args[1]
        let y = v_1.args[0]
        v.reset(OP_ARMSUB_SSHIFT_R_LREG)
        v.add_arg3(x, y, z)
        return true
    }
    loop {
        if v_0.op != OP_ARMSRL {
            break
        }
        let z = v_0.args[1]
        let y = v_0.args[0]
        let x = v_1
        v.reset(OP_ARMRSB_SSHIFT_R_LREG)
        v.add_arg3(x, y, z)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_ARMSRA {
            break
        }
        let z = v_1.args[1]
        let y = v_1.args[0]
        v.reset(OP_ARMSUB_SSHIFT_R_AREG)
        v.add_arg3(x, y, z)
        return true
    }
    loop {
        if v_0.op != OP_ARMSRA {
            break
        }
        let z = v_0.args[1]
        let y = v_0.args[0]
        let x = v_1
        v.reset(OP_ARMRSB_SSHIFT_R_AREG)
        v.add_arg3(x, y, z)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armsub_sshift_ll cmd/compile/internal/ssa.rewriteValueARM_OpARMSUBSshiftLL
function rewrite_value_arm_op_armsub_sshift_ll(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let d = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        v.reset(OP_ARMRSB_SCONST)
        v.aux_int = int32_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSL_LCONST, x.type)
        v0.aux_int = int32_to_aux_int(d)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    loop {
        let d = aux_int_to_int32(v.aux_int)
        let x = v_0
        if v_1.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        v.reset(OP_ARMSUB_SCONST)
        v.aux_int = int32_to_aux_int(c << (d as uint64))
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armsub_sshift_l_lreg cmd/compile/internal/ssa.rewriteValueARM_OpARMSUBSshiftLLreg
function rewrite_value_arm_op_armsub_sshift_l_lreg(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        let y = v_2
        v.reset(OP_ARMRSB_SCONST)
        v.aux_int = int32_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSLL, x.type)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if v_2.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_2.aux_int)
        if not (0 <= c and c < 32) {
            break
        }
        v.reset(OP_ARMSUB_SSHIFT_LL)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armsub_sshift_ra cmd/compile/internal/ssa.rewriteValueARM_OpARMSUBSshiftRA
function rewrite_value_arm_op_armsub_sshift_ra(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let d = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        v.reset(OP_ARMRSB_SCONST)
        v.aux_int = int32_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSR_ACONST, x.type)
        v0.aux_int = int32_to_aux_int(d)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    loop {
        let d = aux_int_to_int32(v.aux_int)
        let x = v_0
        if v_1.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        v.reset(OP_ARMSUB_SCONST)
        v.aux_int = int32_to_aux_int(c >> (d as uint64))
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armsub_sshift_r_areg cmd/compile/internal/ssa.rewriteValueARM_OpARMSUBSshiftRAreg
function rewrite_value_arm_op_armsub_sshift_r_areg(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        let y = v_2
        v.reset(OP_ARMRSB_SCONST)
        v.aux_int = int32_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSRA, x.type)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if v_2.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_2.aux_int)
        if not (0 <= c and c < 32) {
            break
        }
        v.reset(OP_ARMSUB_SSHIFT_RA)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armsub_sshift_rl cmd/compile/internal/ssa.rewriteValueARM_OpARMSUBSshiftRL
function rewrite_value_arm_op_armsub_sshift_rl(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let d = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        v.reset(OP_ARMRSB_SCONST)
        v.aux_int = int32_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSR_LCONST, x.type)
        v0.aux_int = int32_to_aux_int(d)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    loop {
        let d = aux_int_to_int32(v.aux_int)
        let x = v_0
        if v_1.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        v.reset(OP_ARMSUB_SCONST)
        v.aux_int = int32_to_aux_int(((c as uint32) >> (d as uint64)) as int32)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armsub_sshift_r_lreg cmd/compile/internal/ssa.rewriteValueARM_OpARMSUBSshiftRLreg
function rewrite_value_arm_op_armsub_sshift_r_lreg(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        let y = v_2
        v.reset(OP_ARMRSB_SCONST)
        v.aux_int = int32_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSRL, x.type)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if v_2.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_2.aux_int)
        if not (0 <= c and c < 32) {
            break
        }
        v.reset(OP_ARMSUB_SSHIFT_RL)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armsu_bconst cmd/compile/internal/ssa.rewriteValueARM_OpARMSUBconst
function rewrite_value_arm_op_armsu_bconst(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_ARMMOV_WADDR {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym = aux_to_sym(v_0.aux)
        let ptr = v_0.args[0]
        v.reset(OP_ARMMOV_WADDR)
        v.aux_int = int32_to_aux_int(off2 - off1)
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
        let x = v_0
        if not (not is_arm_imm_rot(c as uint32) and is_arm_imm_rot((-c) as uint32)) {
            break
        }
        v.reset(OP_ARMAD_DCONST)
        v.aux_int = int32_to_aux_int(-c)
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        let x = v_0
        if not (buildcfg::goarm.version == 7 and not is_arm_imm_rot(c as uint32) and c as uint32 > 0xffff and (-c) as uint32 <= 0xffff) {
            break
        }
        v.reset(OP_ARMAD_DCONST)
        v.aux_int = int32_to_aux_int(-c)
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let d = aux_int_to_int32(v_0.aux_int)
        v.reset(OP_ARMMOV_WCONST)
        v.aux_int = int32_to_aux_int(d - c)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_ARMSU_BCONST {
            break
        }
        let d = aux_int_to_int32(v_0.aux_int)
        let x = v_0.args[0]
        v.reset(OP_ARMAD_DCONST)
        v.aux_int = int32_to_aux_int(-c - d)
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_ARMAD_DCONST {
            break
        }
        let d = aux_int_to_int32(v_0.aux_int)
        let x = v_0.args[0]
        v.reset(OP_ARMAD_DCONST)
        v.aux_int = int32_to_aux_int(-c + d)
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_ARMRS_BCONST {
            break
        }
        let d = aux_int_to_int32(v_0.aux_int)
        let x = v_0.args[0]
        v.reset(OP_ARMRS_BCONST)
        v.aux_int = int32_to_aux_int(-c + d)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armsu_bshift_ll cmd/compile/internal/ssa.rewriteValueARM_OpARMSUBshiftLL
function rewrite_value_arm_op_armsu_bshift_ll(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let d = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        v.reset(OP_ARMRS_BCONST)
        v.aux_int = int32_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSL_LCONST, x.type)
        v0.aux_int = int32_to_aux_int(d)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    loop {
        let d = aux_int_to_int32(v.aux_int)
        let x = v_0
        if v_1.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        v.reset(OP_ARMSU_BCONST)
        v.aux_int = int32_to_aux_int(c << (d as uint64))
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_ARMSL_LCONST or aux_int_to_int32(v_0.aux_int) != c {
            break
        }
        let x = v_0.args[0]
        if x != v_1 {
            break
        }
        v.reset(OP_ARMMOV_WCONST)
        v.aux_int = int32_to_aux_int(0)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armsu_bshift_l_lreg cmd/compile/internal/ssa.rewriteValueARM_OpARMSUBshiftLLreg
function rewrite_value_arm_op_armsu_bshift_l_lreg(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        let y = v_2
        v.reset(OP_ARMRS_BCONST)
        v.aux_int = int32_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSLL, x.type)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if v_2.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_2.aux_int)
        if not (0 <= c and c < 32) {
            break
        }
        v.reset(OP_ARMSU_BSHIFT_LL)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armsu_bshift_ra cmd/compile/internal/ssa.rewriteValueARM_OpARMSUBshiftRA
function rewrite_value_arm_op_armsu_bshift_ra(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let d = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        v.reset(OP_ARMRS_BCONST)
        v.aux_int = int32_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSR_ACONST, x.type)
        v0.aux_int = int32_to_aux_int(d)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    loop {
        let d = aux_int_to_int32(v.aux_int)
        let x = v_0
        if v_1.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        v.reset(OP_ARMSU_BCONST)
        v.aux_int = int32_to_aux_int(c >> (d as uint64))
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_ARMSR_ACONST or aux_int_to_int32(v_0.aux_int) != c {
            break
        }
        let x = v_0.args[0]
        if x != v_1 {
            break
        }
        v.reset(OP_ARMMOV_WCONST)
        v.aux_int = int32_to_aux_int(0)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armsu_bshift_r_areg cmd/compile/internal/ssa.rewriteValueARM_OpARMSUBshiftRAreg
function rewrite_value_arm_op_armsu_bshift_r_areg(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        let y = v_2
        v.reset(OP_ARMRS_BCONST)
        v.aux_int = int32_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSRA, x.type)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if v_2.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_2.aux_int)
        if not (0 <= c and c < 32) {
            break
        }
        v.reset(OP_ARMSU_BSHIFT_RA)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armsu_bshift_rl cmd/compile/internal/ssa.rewriteValueARM_OpARMSUBshiftRL
function rewrite_value_arm_op_armsu_bshift_rl(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let d = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        v.reset(OP_ARMRS_BCONST)
        v.aux_int = int32_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSR_LCONST, x.type)
        v0.aux_int = int32_to_aux_int(d)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    loop {
        let d = aux_int_to_int32(v.aux_int)
        let x = v_0
        if v_1.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        v.reset(OP_ARMSU_BCONST)
        v.aux_int = int32_to_aux_int(((c as uint32) >> (d as uint64)) as int32)
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_ARMSR_LCONST or aux_int_to_int32(v_0.aux_int) != c {
            break
        }
        let x = v_0.args[0]
        if x != v_1 {
            break
        }
        v.reset(OP_ARMMOV_WCONST)
        v.aux_int = int32_to_aux_int(0)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armsu_bshift_r_lreg cmd/compile/internal/ssa.rewriteValueARM_OpARMSUBshiftRLreg
function rewrite_value_arm_op_armsu_bshift_r_lreg(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        let y = v_2
        v.reset(OP_ARMRS_BCONST)
        v.aux_int = int32_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSRL, x.type)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if v_2.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_2.aux_int)
        if not (0 <= c and c < 32) {
            break
        }
        v.reset(OP_ARMSU_BSHIFT_RL)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armteq cmd/compile/internal/ssa.rewriteValueARM_OpARMTEQ
function rewrite_value_arm_op_armteq(mutable v: &Value) -> boolean {
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                if v_1.op != OP_ARMMOV_WCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int32(v_1.aux_int)
                v.reset(OP_ARMTE_QCONST)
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
                if v_1.op != OP_ARMSL_LCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int32(v_1.aux_int)
                let y = v_1.args[0]
                v.reset(OP_ARMTE_QSHIFT_LL)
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
                if v_1.op != OP_ARMSR_LCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int32(v_1.aux_int)
                let y = v_1.args[0]
                v.reset(OP_ARMTE_QSHIFT_RL)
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
                if v_1.op != OP_ARMSR_ACONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int32(v_1.aux_int)
                let y = v_1.args[0]
                v.reset(OP_ARMTE_QSHIFT_RA)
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
                if v_1.op != OP_ARMSLL {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let z = v_1.args[1]
                let y = v_1.args[0]
                v.reset(OP_ARMTE_QSHIFT_L_LREG)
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
                let x = v_0
                if v_1.op != OP_ARMSRL {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let z = v_1.args[1]
                let y = v_1.args[0]
                v.reset(OP_ARMTE_QSHIFT_R_LREG)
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
                let x = v_0
                if v_1.op != OP_ARMSRA {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let z = v_1.args[1]
                let y = v_1.args[0]
                v.reset(OP_ARMTE_QSHIFT_R_AREG)
                v.add_arg3(x, y, z)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    return false
}

//go:linkname rewrite_value_arm_op_armte_qconst cmd/compile/internal/ssa.rewriteValueARM_OpARMTEQconst
function rewrite_value_arm_op_armte_qconst(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let y = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let x = aux_int_to_int32(v_0.aux_int)
        v.reset(OP_ARM_FLAG_CONSTANT)
        v.aux_int = flag_constant_to_aux_int(logic_flags32(x ^ y))
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armte_qshift_ll cmd/compile/internal/ssa.rewriteValueARM_OpARMTEQshiftLL
function rewrite_value_arm_op_armte_qshift_ll(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let d = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        v.reset(OP_ARMTE_QCONST)
        v.aux_int = int32_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSL_LCONST, x.type)
        v0.aux_int = int32_to_aux_int(d)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    loop {
        let d = aux_int_to_int32(v.aux_int)
        let x = v_0
        if v_1.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        v.reset(OP_ARMTE_QCONST)
        v.aux_int = int32_to_aux_int(c << (d as uint64))
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armte_qshift_l_lreg cmd/compile/internal/ssa.rewriteValueARM_OpARMTEQshiftLLreg
function rewrite_value_arm_op_armte_qshift_l_lreg(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        let y = v_2
        v.reset(OP_ARMTE_QCONST)
        v.aux_int = int32_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSLL, x.type)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if v_2.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_2.aux_int)
        if not (0 <= c and c < 32) {
            break
        }
        v.reset(OP_ARMTE_QSHIFT_LL)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armte_qshift_ra cmd/compile/internal/ssa.rewriteValueARM_OpARMTEQshiftRA
function rewrite_value_arm_op_armte_qshift_ra(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let d = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        v.reset(OP_ARMTE_QCONST)
        v.aux_int = int32_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSR_ACONST, x.type)
        v0.aux_int = int32_to_aux_int(d)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    loop {
        let d = aux_int_to_int32(v.aux_int)
        let x = v_0
        if v_1.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        v.reset(OP_ARMTE_QCONST)
        v.aux_int = int32_to_aux_int(c >> (d as uint64))
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armte_qshift_r_areg cmd/compile/internal/ssa.rewriteValueARM_OpARMTEQshiftRAreg
function rewrite_value_arm_op_armte_qshift_r_areg(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        let y = v_2
        v.reset(OP_ARMTE_QCONST)
        v.aux_int = int32_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSRA, x.type)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if v_2.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_2.aux_int)
        if not (0 <= c and c < 32) {
            break
        }
        v.reset(OP_ARMTE_QSHIFT_RA)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armte_qshift_rl cmd/compile/internal/ssa.rewriteValueARM_OpARMTEQshiftRL
function rewrite_value_arm_op_armte_qshift_rl(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let d = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        v.reset(OP_ARMTE_QCONST)
        v.aux_int = int32_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSR_LCONST, x.type)
        v0.aux_int = int32_to_aux_int(d)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    loop {
        let d = aux_int_to_int32(v.aux_int)
        let x = v_0
        if v_1.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        v.reset(OP_ARMTE_QCONST)
        v.aux_int = int32_to_aux_int(((c as uint32) >> (d as uint64)) as int32)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armte_qshift_r_lreg cmd/compile/internal/ssa.rewriteValueARM_OpARMTEQshiftRLreg
function rewrite_value_arm_op_armte_qshift_r_lreg(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        let y = v_2
        v.reset(OP_ARMTE_QCONST)
        v.aux_int = int32_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSRL, x.type)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if v_2.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_2.aux_int)
        if not (0 <= c and c < 32) {
            break
        }
        v.reset(OP_ARMTE_QSHIFT_RL)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armtst cmd/compile/internal/ssa.rewriteValueARM_OpARMTST
function rewrite_value_arm_op_armtst(mutable v: &Value) -> boolean {
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                if v_1.op != OP_ARMMOV_WCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int32(v_1.aux_int)
                v.reset(OP_ARMTS_TCONST)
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
                if v_1.op != OP_ARMSL_LCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int32(v_1.aux_int)
                let y = v_1.args[0]
                v.reset(OP_ARMTS_TSHIFT_LL)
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
                if v_1.op != OP_ARMSR_LCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int32(v_1.aux_int)
                let y = v_1.args[0]
                v.reset(OP_ARMTS_TSHIFT_RL)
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
                if v_1.op != OP_ARMSR_ACONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int32(v_1.aux_int)
                let y = v_1.args[0]
                v.reset(OP_ARMTS_TSHIFT_RA)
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
                if v_1.op != OP_ARMSLL {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let z = v_1.args[1]
                let y = v_1.args[0]
                v.reset(OP_ARMTS_TSHIFT_L_LREG)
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
                let x = v_0
                if v_1.op != OP_ARMSRL {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let z = v_1.args[1]
                let y = v_1.args[0]
                v.reset(OP_ARMTS_TSHIFT_R_LREG)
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
                let x = v_0
                if v_1.op != OP_ARMSRA {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let z = v_1.args[1]
                let y = v_1.args[0]
                v.reset(OP_ARMTS_TSHIFT_R_AREG)
                v.add_arg3(x, y, z)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    return false
}

//go:linkname rewrite_value_arm_op_armts_tconst cmd/compile/internal/ssa.rewriteValueARM_OpARMTSTconst
function rewrite_value_arm_op_armts_tconst(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let y = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let x = aux_int_to_int32(v_0.aux_int)
        v.reset(OP_ARM_FLAG_CONSTANT)
        v.aux_int = flag_constant_to_aux_int(logic_flags32(x & y))
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armts_tshift_ll cmd/compile/internal/ssa.rewriteValueARM_OpARMTSTshiftLL
function rewrite_value_arm_op_armts_tshift_ll(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let d = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        v.reset(OP_ARMTS_TCONST)
        v.aux_int = int32_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSL_LCONST, x.type)
        v0.aux_int = int32_to_aux_int(d)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    loop {
        let d = aux_int_to_int32(v.aux_int)
        let x = v_0
        if v_1.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        v.reset(OP_ARMTS_TCONST)
        v.aux_int = int32_to_aux_int(c << (d as uint64))
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armts_tshift_l_lreg cmd/compile/internal/ssa.rewriteValueARM_OpARMTSTshiftLLreg
function rewrite_value_arm_op_armts_tshift_l_lreg(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        let y = v_2
        v.reset(OP_ARMTS_TCONST)
        v.aux_int = int32_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSLL, x.type)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if v_2.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_2.aux_int)
        if not (0 <= c and c < 32) {
            break
        }
        v.reset(OP_ARMTS_TSHIFT_LL)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armts_tshift_ra cmd/compile/internal/ssa.rewriteValueARM_OpARMTSTshiftRA
function rewrite_value_arm_op_armts_tshift_ra(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let d = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        v.reset(OP_ARMTS_TCONST)
        v.aux_int = int32_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSR_ACONST, x.type)
        v0.aux_int = int32_to_aux_int(d)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    loop {
        let d = aux_int_to_int32(v.aux_int)
        let x = v_0
        if v_1.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        v.reset(OP_ARMTS_TCONST)
        v.aux_int = int32_to_aux_int(c >> (d as uint64))
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armts_tshift_r_areg cmd/compile/internal/ssa.rewriteValueARM_OpARMTSTshiftRAreg
function rewrite_value_arm_op_armts_tshift_r_areg(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        let y = v_2
        v.reset(OP_ARMTS_TCONST)
        v.aux_int = int32_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSRA, x.type)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if v_2.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_2.aux_int)
        if not (0 <= c and c < 32) {
            break
        }
        v.reset(OP_ARMTS_TSHIFT_RA)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armts_tshift_rl cmd/compile/internal/ssa.rewriteValueARM_OpARMTSTshiftRL
function rewrite_value_arm_op_armts_tshift_rl(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let d = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        v.reset(OP_ARMTS_TCONST)
        v.aux_int = int32_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSR_LCONST, x.type)
        v0.aux_int = int32_to_aux_int(d)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    loop {
        let d = aux_int_to_int32(v.aux_int)
        let x = v_0
        if v_1.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        v.reset(OP_ARMTS_TCONST)
        v.aux_int = int32_to_aux_int(((c as uint32) >> (d as uint64)) as int32)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armts_tshift_r_lreg cmd/compile/internal/ssa.rewriteValueARM_OpARMTSTshiftRLreg
function rewrite_value_arm_op_armts_tshift_r_lreg(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        let y = v_2
        v.reset(OP_ARMTS_TCONST)
        v.aux_int = int32_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSRL, x.type)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if v_2.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_2.aux_int)
        if not (0 <= c and c < 32) {
            break
        }
        v.reset(OP_ARMTS_TSHIFT_RL)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armxor cmd/compile/internal/ssa.rewriteValueARM_OpARMXOR
function rewrite_value_arm_op_armxor(mutable v: &Value) -> boolean {
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                if v_1.op != OP_ARMMOV_WCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int32(v_1.aux_int)
                v.reset(OP_ARMXO_RCONST)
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
                if v_1.op != OP_ARMSL_LCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int32(v_1.aux_int)
                let y = v_1.args[0]
                v.reset(OP_ARMXO_RSHIFT_LL)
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
                if v_1.op != OP_ARMSR_LCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int32(v_1.aux_int)
                let y = v_1.args[0]
                v.reset(OP_ARMXO_RSHIFT_RL)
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
                if v_1.op != OP_ARMSR_ACONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int32(v_1.aux_int)
                let y = v_1.args[0]
                v.reset(OP_ARMXO_RSHIFT_RA)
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
                if v_1.op != OP_ARMSR_RCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int32(v_1.aux_int)
                let y = v_1.args[0]
                v.reset(OP_ARMXO_RSHIFT_RR)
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
                if v_1.op != OP_ARMSLL {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let z = v_1.args[1]
                let y = v_1.args[0]
                v.reset(OP_ARMXO_RSHIFT_L_LREG)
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
                let x = v_0
                if v_1.op != OP_ARMSRL {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let z = v_1.args[1]
                let y = v_1.args[0]
                v.reset(OP_ARMXO_RSHIFT_R_LREG)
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
                let x = v_0
                if v_1.op != OP_ARMSRA {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let z = v_1.args[1]
                let y = v_1.args[0]
                v.reset(OP_ARMXO_RSHIFT_R_AREG)
                v.add_arg3(x, y, z)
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
        v.reset(OP_ARMMOV_WCONST)
        v.aux_int = int32_to_aux_int(0)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armxo_rconst cmd/compile/internal/ssa.rewriteValueARM_OpARMXORconst
function rewrite_value_arm_op_armxo_rconst(mutable v: &Value) -> boolean {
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
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let d = aux_int_to_int32(v_0.aux_int)
        v.reset(OP_ARMMOV_WCONST)
        v.aux_int = int32_to_aux_int(c ^ d)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_ARMXO_RCONST {
            break
        }
        let d = aux_int_to_int32(v_0.aux_int)
        let x = v_0.args[0]
        v.reset(OP_ARMXO_RCONST)
        v.aux_int = int32_to_aux_int(c ^ d)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armxo_rshift_ll cmd/compile/internal/ssa.rewriteValueARM_OpARMXORshiftLL
function rewrite_value_arm_op_armxo_rshift_ll(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let d = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        v.reset(OP_ARMXO_RCONST)
        v.aux_int = int32_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSL_LCONST, x.type)
        v0.aux_int = int32_to_aux_int(d)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    loop {
        let d = aux_int_to_int32(v.aux_int)
        let x = v_0
        if v_1.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        v.reset(OP_ARMXO_RCONST)
        v.aux_int = int32_to_aux_int(c << (d as uint64))
        v.add_arg(x)
        return true
    }
    loop {
        if v.type != typ.u_int16 or aux_int_to_int32(v.aux_int) != 8 or v_0.op != OP_ARMBFXU or v_0.type != typ.u_int16 or aux_int_to_int32(v_0.aux_int) != arm_bf_aux_int(8, 8) as int32 {
            break
        }
        let x = v_0.args[0]
        if x != v_1 {
            break
        }
        v.reset(OP_ARMREV16)
        v.add_arg(x)
        return true
    }
    loop {
        if v.type != typ.u_int16 or aux_int_to_int32(v.aux_int) != 8 or v_0.op != OP_ARMSR_LCONST or v_0.type != typ.u_int16 or aux_int_to_int32(v_0.aux_int) != 24 {
            break
        }
        let v_0_0 = v_0.args[0]
        if v_0_0.op != OP_ARMSL_LCONST or aux_int_to_int32(v_0_0.aux_int) != 16 {
            break
        }
        let x = v_0_0.args[0]
        if x != v_1 or not (buildcfg::goarm.version >= 6) {
            break
        }
        v.reset(OP_ARMREV16)
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_ARMSL_LCONST or aux_int_to_int32(v_0.aux_int) != c {
            break
        }
        let x = v_0.args[0]
        if x != v_1 {
            break
        }
        v.reset(OP_ARMMOV_WCONST)
        v.aux_int = int32_to_aux_int(0)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armxo_rshift_l_lreg cmd/compile/internal/ssa.rewriteValueARM_OpARMXORshiftLLreg
function rewrite_value_arm_op_armxo_rshift_l_lreg(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        let y = v_2
        v.reset(OP_ARMXO_RCONST)
        v.aux_int = int32_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSLL, x.type)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if v_2.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_2.aux_int)
        if not (0 <= c and c < 32) {
            break
        }
        v.reset(OP_ARMXO_RSHIFT_LL)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armxo_rshift_ra cmd/compile/internal/ssa.rewriteValueARM_OpARMXORshiftRA
function rewrite_value_arm_op_armxo_rshift_ra(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let d = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        v.reset(OP_ARMXO_RCONST)
        v.aux_int = int32_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSR_ACONST, x.type)
        v0.aux_int = int32_to_aux_int(d)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    loop {
        let d = aux_int_to_int32(v.aux_int)
        let x = v_0
        if v_1.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        v.reset(OP_ARMXO_RCONST)
        v.aux_int = int32_to_aux_int(c >> (d as uint64))
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_ARMSR_ACONST or aux_int_to_int32(v_0.aux_int) != c {
            break
        }
        let x = v_0.args[0]
        if x != v_1 {
            break
        }
        v.reset(OP_ARMMOV_WCONST)
        v.aux_int = int32_to_aux_int(0)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armxo_rshift_r_areg cmd/compile/internal/ssa.rewriteValueARM_OpARMXORshiftRAreg
function rewrite_value_arm_op_armxo_rshift_r_areg(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        let y = v_2
        v.reset(OP_ARMXO_RCONST)
        v.aux_int = int32_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSRA, x.type)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if v_2.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_2.aux_int)
        if not (0 <= c and c < 32) {
            break
        }
        v.reset(OP_ARMXO_RSHIFT_RA)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armxo_rshift_rl cmd/compile/internal/ssa.rewriteValueARM_OpARMXORshiftRL
function rewrite_value_arm_op_armxo_rshift_rl(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let d = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        v.reset(OP_ARMXO_RCONST)
        v.aux_int = int32_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSR_LCONST, x.type)
        v0.aux_int = int32_to_aux_int(d)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    loop {
        let d = aux_int_to_int32(v.aux_int)
        let x = v_0
        if v_1.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        v.reset(OP_ARMXO_RCONST)
        v.aux_int = int32_to_aux_int(((c as uint32) >> (d as uint64)) as int32)
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_ARMSR_LCONST or aux_int_to_int32(v_0.aux_int) != c {
            break
        }
        let x = v_0.args[0]
        if x != v_1 {
            break
        }
        v.reset(OP_ARMMOV_WCONST)
        v.aux_int = int32_to_aux_int(0)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armxo_rshift_r_lreg cmd/compile/internal/ssa.rewriteValueARM_OpARMXORshiftRLreg
function rewrite_value_arm_op_armxo_rshift_r_lreg(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        let y = v_2
        v.reset(OP_ARMXO_RCONST)
        v.aux_int = int32_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSRL, x.type)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if v_2.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_2.aux_int)
        if not (0 <= c and c < 32) {
            break
        }
        v.reset(OP_ARMXO_RSHIFT_RL)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_armxo_rshift_rr cmd/compile/internal/ssa.rewriteValueARM_OpARMXORshiftRR
function rewrite_value_arm_op_armxo_rshift_rr(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let d = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        v.reset(OP_ARMXO_RCONST)
        v.aux_int = int32_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSR_RCONST, x.type)
        v0.aux_int = int32_to_aux_int(d)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    loop {
        let d = aux_int_to_int32(v.aux_int)
        let x = v_0
        if v_1.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        v.reset(OP_ARMXO_RCONST)
        v.aux_int = int32_to_aux_int((((c as uint32) >> (d as uint64)) | ((c as uint32) << ((32 - d) as uint64))) as int32)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_addr cmd/compile/internal/ssa.rewriteValueARM_OpAddr
function rewrite_value_arm_op_addr(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let sym = aux_to_sym(v.aux)
        let base = v_0
        v.reset(OP_ARMMOV_WADDR)
        v.aux = sym_to_aux(sym)
        v.add_arg(base)
        return true
    }
}

//go:linkname rewrite_value_arm_op_avg32u cmd/compile/internal/ssa.rewriteValueARM_OpAvg32u
function rewrite_value_arm_op_avg32u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_ARMADD)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSR_LCONST, t)
        v0.aux_int = int32_to_aux_int(1)
        let mutable v1 = b.new_value0(v.pos, OP_ARMSUB, t)
        v1.add_arg2(x, y)
        v0.add_arg(v1)
        v.add_arg2(v0, y)
        return true
    }
}

//go:linkname rewrite_value_arm_op_bit_len16 cmd/compile/internal/ssa.rewriteValueARM_OpBitLen16
function rewrite_value_arm_op_bit_len16(mutable v: &Value) -> boolean {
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

//go:linkname rewrite_value_arm_op_bit_len32 cmd/compile/internal/ssa.rewriteValueARM_OpBitLen32
function rewrite_value_arm_op_bit_len32(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let t = v.type
        let x = v_0
        v.reset(OP_ARMRS_BCONST)
        v.aux_int = int32_to_aux_int(32)
        let mutable v0 = b.new_value0(v.pos, OP_ARMCLZ, t)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_arm_op_bit_len8 cmd/compile/internal/ssa.rewriteValueARM_OpBitLen8
function rewrite_value_arm_op_bit_len8(mutable v: &Value) -> boolean {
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

//go:linkname rewrite_value_arm_op_bswap32 cmd/compile/internal/ssa.rewriteValueARM_OpBswap32
function rewrite_value_arm_op_bswap32(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let t = v.type
        let x = v_0
        if not (buildcfg::goarm.version == 5) {
            break
        }
        v.reset(OP_ARMXOR)
        v.type = t
        let mutable v0 = b.new_value0(v.pos, OP_ARMSR_LCONST, t)
        v0.aux_int = int32_to_aux_int(8)
        let mutable v1 = b.new_value0(v.pos, OP_ARMBI_CCONST, t)
        v1.aux_int = int32_to_aux_int(0xff0000)
        let mutable v2 = b.new_value0(v.pos, OP_ARMXOR, t)
        let mutable v3 = b.new_value0(v.pos, OP_ARMSR_RCONST, t)
        v3.aux_int = int32_to_aux_int(16)
        v3.add_arg(x)
        v2.add_arg2(x, v3)
        v1.add_arg(v2)
        v0.add_arg(v1)
        let mutable v4 = b.new_value0(v.pos, OP_ARMSR_RCONST, t)
        v4.aux_int = int32_to_aux_int(8)
        v4.add_arg(x)
        v.add_arg2(v0, v4)
        return true
    }
    loop {
        let x = v_0
        if not (buildcfg::goarm.version >= 6) {
            break
        }
        v.reset(OP_ARMREV)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_const16 cmd/compile/internal/ssa.rewriteValueARM_OpConst16
function rewrite_value_arm_op_const16(mutable v: &Value) -> boolean {
    loop {
        let val = aux_int_to_int16(v.aux_int)
        v.reset(OP_ARMMOV_WCONST)
        v.aux_int = int32_to_aux_int(val as int32)
        return true
    }
}

//go:linkname rewrite_value_arm_op_const32 cmd/compile/internal/ssa.rewriteValueARM_OpConst32
function rewrite_value_arm_op_const32(mutable v: &Value) -> boolean {
    loop {
        let val = aux_int_to_int32(v.aux_int)
        v.reset(OP_ARMMOV_WCONST)
        v.aux_int = int32_to_aux_int(val as int32)
        return true
    }
}

//go:linkname rewrite_value_arm_op_const32_f cmd/compile/internal/ssa.rewriteValueARM_OpConst32F
function rewrite_value_arm_op_const32_f(mutable v: &Value) -> boolean {
    loop {
        let val = aux_int_to_float32(v.aux_int)
        v.reset(OP_ARMMOV_FCONST)
        v.aux_int = float64_to_aux_int(val as float)
        return true
    }
}

//go:linkname rewrite_value_arm_op_const64_f cmd/compile/internal/ssa.rewriteValueARM_OpConst64F
function rewrite_value_arm_op_const64_f(mutable v: &Value) -> boolean {
    loop {
        let val = aux_int_to_float64(v.aux_int)
        v.reset(OP_ARMMOV_DCONST)
        v.aux_int = float64_to_aux_int(val as float)
        return true
    }
}

//go:linkname rewrite_value_arm_op_const8 cmd/compile/internal/ssa.rewriteValueARM_OpConst8
function rewrite_value_arm_op_const8(mutable v: &Value) -> boolean {
    loop {
        let val = aux_int_to_int8(v.aux_int)
        v.reset(OP_ARMMOV_WCONST)
        v.aux_int = int32_to_aux_int(val as int32)
        return true
    }
}

//go:linkname rewrite_value_arm_op_const_bool cmd/compile/internal/ssa.rewriteValueARM_OpConstBool
function rewrite_value_arm_op_const_bool(mutable v: &Value) -> boolean {
    loop {
        let t = aux_int_to_bool(v.aux_int)
        v.reset(OP_ARMMOV_WCONST)
        v.aux_int = int32_to_aux_int(b2i32(t))
        return true
    }
}

//go:linkname rewrite_value_arm_op_const_nil cmd/compile/internal/ssa.rewriteValueARM_OpConstNil
function rewrite_value_arm_op_const_nil(mutable v: &Value) -> boolean {
    loop {
        v.reset(OP_ARMMOV_WCONST)
        v.aux_int = int32_to_aux_int(0)
        return true
    }
}

//go:linkname rewrite_value_arm_op_ctz16 cmd/compile/internal/ssa.rewriteValueARM_OpCtz16
function rewrite_value_arm_op_ctz16(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let x = v_0
        if not (buildcfg::goarm.version <= 6) {
            break
        }
        v.reset(OP_ARMRS_BCONST)
        v.aux_int = int32_to_aux_int(32)
        let mutable v0 = b.new_value0(v.pos, OP_ARMCLZ, t)
        let mutable v1 = b.new_value0(v.pos, OP_ARMSU_BCONST, typ.u_int32)
        v1.aux_int = int32_to_aux_int(1)
        let mutable v2 = b.new_value0(v.pos, OP_ARMAND, typ.u_int32)
        let mutable v3 = b.new_value0(v.pos, OP_ARMO_RCONST, typ.u_int32)
        v3.aux_int = int32_to_aux_int(0x10000)
        v3.add_arg(x)
        let mutable v4 = b.new_value0(v.pos, OP_ARMRS_BCONST, typ.u_int32)
        v4.aux_int = int32_to_aux_int(0)
        v4.add_arg(v3)
        v2.add_arg2(v3, v4)
        v1.add_arg(v2)
        v0.add_arg(v1)
        v.add_arg(v0)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        if not (buildcfg::goarm.version == 7) {
            break
        }
        v.reset(OP_ARMCLZ)
        v.type = t
        let mutable v0 = b.new_value0(v.pos, OP_ARMRBIT, typ.u_int32)
        let mutable v1 = b.new_value0(v.pos, OP_ARMO_RCONST, typ.u_int32)
        v1.aux_int = int32_to_aux_int(0x10000)
        v1.add_arg(x)
        v0.add_arg(v1)
        v.add_arg(v0)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_ctz32 cmd/compile/internal/ssa.rewriteValueARM_OpCtz32
function rewrite_value_arm_op_ctz32(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let t = v.type
        let x = v_0
        if not (buildcfg::goarm.version <= 6) {
            break
        }
        v.reset(OP_ARMRS_BCONST)
        v.aux_int = int32_to_aux_int(32)
        let mutable v0 = b.new_value0(v.pos, OP_ARMCLZ, t)
        let mutable v1 = b.new_value0(v.pos, OP_ARMSU_BCONST, t)
        v1.aux_int = int32_to_aux_int(1)
        let mutable v2 = b.new_value0(v.pos, OP_ARMAND, t)
        let mutable v3 = b.new_value0(v.pos, OP_ARMRS_BCONST, t)
        v3.aux_int = int32_to_aux_int(0)
        v3.add_arg(x)
        v2.add_arg2(x, v3)
        v1.add_arg(v2)
        v0.add_arg(v1)
        v.add_arg(v0)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        if not (buildcfg::goarm.version == 7) {
            break
        }
        v.reset(OP_ARMCLZ)
        v.type = t
        let mutable v0 = b.new_value0(v.pos, OP_ARMRBIT, t)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_ctz8 cmd/compile/internal/ssa.rewriteValueARM_OpCtz8
function rewrite_value_arm_op_ctz8(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let x = v_0
        if not (buildcfg::goarm.version <= 6) {
            break
        }
        v.reset(OP_ARMRS_BCONST)
        v.aux_int = int32_to_aux_int(32)
        let mutable v0 = b.new_value0(v.pos, OP_ARMCLZ, t)
        let mutable v1 = b.new_value0(v.pos, OP_ARMSU_BCONST, typ.u_int32)
        v1.aux_int = int32_to_aux_int(1)
        let mutable v2 = b.new_value0(v.pos, OP_ARMAND, typ.u_int32)
        let mutable v3 = b.new_value0(v.pos, OP_ARMO_RCONST, typ.u_int32)
        v3.aux_int = int32_to_aux_int(0x100)
        v3.add_arg(x)
        let mutable v4 = b.new_value0(v.pos, OP_ARMRS_BCONST, typ.u_int32)
        v4.aux_int = int32_to_aux_int(0)
        v4.add_arg(v3)
        v2.add_arg2(v3, v4)
        v1.add_arg(v2)
        v0.add_arg(v1)
        v.add_arg(v0)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        if not (buildcfg::goarm.version == 7) {
            break
        }
        v.reset(OP_ARMCLZ)
        v.type = t
        let mutable v0 = b.new_value0(v.pos, OP_ARMRBIT, typ.u_int32)
        let mutable v1 = b.new_value0(v.pos, OP_ARMO_RCONST, typ.u_int32)
        v1.aux_int = int32_to_aux_int(0x100)
        v1.add_arg(x)
        v0.add_arg(v1)
        v.add_arg(v0)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_div16 cmd/compile/internal/ssa.rewriteValueARM_OpDiv16
function rewrite_value_arm_op_div16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_DIV32)
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT16TO32, typ.int32)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_SIGN_EXT16TO32, typ.int32)
        v1.add_arg(y)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_arm_op_div16u cmd/compile/internal/ssa.rewriteValueARM_OpDiv16u
function rewrite_value_arm_op_div16u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_DIV32U)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT16TO32, typ.u_int32)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT16TO32, typ.u_int32)
        v1.add_arg(y)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_arm_op_div32 cmd/compile/internal/ssa.rewriteValueARM_OpDiv32
function rewrite_value_arm_op_div32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARMSUB)
        let mutable v0 = b.new_value0(v.pos, OP_ARMXOR, typ.u_int32)
        let mutable v1 = b.new_value0(v.pos, OP_SELECT0, typ.u_int32)
        let mutable v2 = b.new_value0(v.pos, OP_ARMCAL_LUDIV, types::new_tuple(typ.u_int32, typ.u_int32))
        let mutable v3 = b.new_value0(v.pos, OP_ARMSUB, typ.u_int32)
        let mutable v4 = b.new_value0(v.pos, OP_ARMXOR, typ.u_int32)
        let mutable v5 = b.new_value0(v.pos, OP_SIGNMASK, typ.int32)
        v5.add_arg(x)
        v4.add_arg2(x, v5)
        v3.add_arg2(v4, v5)
        let mutable v6 = b.new_value0(v.pos, OP_ARMSUB, typ.u_int32)
        let mutable v7 = b.new_value0(v.pos, OP_ARMXOR, typ.u_int32)
        let mutable v8 = b.new_value0(v.pos, OP_SIGNMASK, typ.int32)
        v8.add_arg(y)
        v7.add_arg2(y, v8)
        v6.add_arg2(v7, v8)
        v2.add_arg2(v3, v6)
        v1.add_arg(v2)
        let mutable v9 = b.new_value0(v.pos, OP_SIGNMASK, typ.int32)
        let mutable v10 = b.new_value0(v.pos, OP_ARMXOR, typ.u_int32)
        v10.add_arg2(x, y)
        v9.add_arg(v10)
        v0.add_arg2(v1, v9)
        v.add_arg2(v0, v9)
        return true
    }
}

//go:linkname rewrite_value_arm_op_div32u cmd/compile/internal/ssa.rewriteValueARM_OpDiv32u
function rewrite_value_arm_op_div32u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_SELECT0)
        v.type = typ.u_int32
        let mutable v0 = b.new_value0(v.pos, OP_ARMCAL_LUDIV, types::new_tuple(typ.u_int32, typ.u_int32))
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_arm_op_div8 cmd/compile/internal/ssa.rewriteValueARM_OpDiv8
function rewrite_value_arm_op_div8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_DIV32)
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT8TO32, typ.int32)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_SIGN_EXT8TO32, typ.int32)
        v1.add_arg(y)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_arm_op_div8u cmd/compile/internal/ssa.rewriteValueARM_OpDiv8u
function rewrite_value_arm_op_div8u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_DIV32U)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT8TO32, typ.u_int32)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT8TO32, typ.u_int32)
        v1.add_arg(y)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_arm_op_eq16 cmd/compile/internal/ssa.rewriteValueARM_OpEq16
function rewrite_value_arm_op_eq16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARM_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_ARMCMP, types::type_flags)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT16TO32, typ.u_int32)
        v1.add_arg(x)
        let mutable v2 = b.new_value0(v.pos, OP_ZERO_EXT16TO32, typ.u_int32)
        v2.add_arg(y)
        v0.add_arg2(v1, v2)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_arm_op_eq32 cmd/compile/internal/ssa.rewriteValueARM_OpEq32
function rewrite_value_arm_op_eq32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARM_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_ARMCMP, types::type_flags)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_arm_op_eq32_f cmd/compile/internal/ssa.rewriteValueARM_OpEq32F
function rewrite_value_arm_op_eq32_f(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARM_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_ARMCMPF, types::type_flags)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_arm_op_eq64_f cmd/compile/internal/ssa.rewriteValueARM_OpEq64F
function rewrite_value_arm_op_eq64_f(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARM_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_ARMCMPD, types::type_flags)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_arm_op_eq8 cmd/compile/internal/ssa.rewriteValueARM_OpEq8
function rewrite_value_arm_op_eq8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARM_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_ARMCMP, types::type_flags)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT8TO32, typ.u_int32)
        v1.add_arg(x)
        let mutable v2 = b.new_value0(v.pos, OP_ZERO_EXT8TO32, typ.u_int32)
        v2.add_arg(y)
        v0.add_arg2(v1, v2)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_arm_op_eq_b cmd/compile/internal/ssa.rewriteValueARM_OpEqB
function rewrite_value_arm_op_eq_b(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARMXO_RCONST)
        v.aux_int = int32_to_aux_int(1)
        let mutable v0 = b.new_value0(v.pos, OP_ARMXOR, typ.bool)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_arm_op_eq_ptr cmd/compile/internal/ssa.rewriteValueARM_OpEqPtr
function rewrite_value_arm_op_eq_ptr(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARM_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_ARMCMP, types::type_flags)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_arm_op_fma cmd/compile/internal/ssa.rewriteValueARM_OpFMA
function rewrite_value_arm_op_fma(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        let y = v_1
        let z = v_2
        v.reset(OP_ARMFMULAD)
        v.add_arg3(z, x, y)
        return true
    }
}

//go:linkname rewrite_value_arm_op_is_in_bounds cmd/compile/internal/ssa.rewriteValueARM_OpIsInBounds
function rewrite_value_arm_op_is_in_bounds(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let idx = v_0
        let len = v_1
        v.reset(OP_ARM_LESS_THAN_U)
        let mutable v0 = b.new_value0(v.pos, OP_ARMCMP, types::type_flags)
        v0.add_arg2(idx, len)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_arm_op_is_non_nil cmd/compile/internal/ssa.rewriteValueARM_OpIsNonNil
function rewrite_value_arm_op_is_non_nil(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let ptr = v_0
        v.reset(OP_ARM_NOT_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_ARMCM_PCONST, types::type_flags)
        v0.aux_int = int32_to_aux_int(0)
        v0.add_arg(ptr)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_arm_op_is_slice_in_bounds cmd/compile/internal/ssa.rewriteValueARM_OpIsSliceInBounds
function rewrite_value_arm_op_is_slice_in_bounds(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let idx = v_0
        let len = v_1
        v.reset(OP_ARM_LESS_EQUAL_U)
        let mutable v0 = b.new_value0(v.pos, OP_ARMCMP, types::type_flags)
        v0.add_arg2(idx, len)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_arm_op_leq16 cmd/compile/internal/ssa.rewriteValueARM_OpLeq16
function rewrite_value_arm_op_leq16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARM_LESS_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_ARMCMP, types::type_flags)
        let mutable v1 = b.new_value0(v.pos, OP_SIGN_EXT16TO32, typ.int32)
        v1.add_arg(x)
        let mutable v2 = b.new_value0(v.pos, OP_SIGN_EXT16TO32, typ.int32)
        v2.add_arg(y)
        v0.add_arg2(v1, v2)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_arm_op_leq16_u cmd/compile/internal/ssa.rewriteValueARM_OpLeq16U
function rewrite_value_arm_op_leq16_u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARM_LESS_EQUAL_U)
        let mutable v0 = b.new_value0(v.pos, OP_ARMCMP, types::type_flags)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT16TO32, typ.u_int32)
        v1.add_arg(x)
        let mutable v2 = b.new_value0(v.pos, OP_ZERO_EXT16TO32, typ.u_int32)
        v2.add_arg(y)
        v0.add_arg2(v1, v2)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_arm_op_leq32 cmd/compile/internal/ssa.rewriteValueARM_OpLeq32
function rewrite_value_arm_op_leq32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARM_LESS_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_ARMCMP, types::type_flags)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_arm_op_leq32_f cmd/compile/internal/ssa.rewriteValueARM_OpLeq32F
function rewrite_value_arm_op_leq32_f(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARM_GREATER_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_ARMCMPF, types::type_flags)
        v0.add_arg2(y, x)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_arm_op_leq32_u cmd/compile/internal/ssa.rewriteValueARM_OpLeq32U
function rewrite_value_arm_op_leq32_u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARM_LESS_EQUAL_U)
        let mutable v0 = b.new_value0(v.pos, OP_ARMCMP, types::type_flags)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_arm_op_leq64_f cmd/compile/internal/ssa.rewriteValueARM_OpLeq64F
function rewrite_value_arm_op_leq64_f(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARM_GREATER_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_ARMCMPD, types::type_flags)
        v0.add_arg2(y, x)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_arm_op_leq8 cmd/compile/internal/ssa.rewriteValueARM_OpLeq8
function rewrite_value_arm_op_leq8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARM_LESS_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_ARMCMP, types::type_flags)
        let mutable v1 = b.new_value0(v.pos, OP_SIGN_EXT8TO32, typ.int32)
        v1.add_arg(x)
        let mutable v2 = b.new_value0(v.pos, OP_SIGN_EXT8TO32, typ.int32)
        v2.add_arg(y)
        v0.add_arg2(v1, v2)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_arm_op_leq8_u cmd/compile/internal/ssa.rewriteValueARM_OpLeq8U
function rewrite_value_arm_op_leq8_u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARM_LESS_EQUAL_U)
        let mutable v0 = b.new_value0(v.pos, OP_ARMCMP, types::type_flags)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT8TO32, typ.u_int32)
        v1.add_arg(x)
        let mutable v2 = b.new_value0(v.pos, OP_ZERO_EXT8TO32, typ.u_int32)
        v2.add_arg(y)
        v0.add_arg2(v1, v2)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_arm_op_less16 cmd/compile/internal/ssa.rewriteValueARM_OpLess16
function rewrite_value_arm_op_less16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARM_LESS_THAN)
        let mutable v0 = b.new_value0(v.pos, OP_ARMCMP, types::type_flags)
        let mutable v1 = b.new_value0(v.pos, OP_SIGN_EXT16TO32, typ.int32)
        v1.add_arg(x)
        let mutable v2 = b.new_value0(v.pos, OP_SIGN_EXT16TO32, typ.int32)
        v2.add_arg(y)
        v0.add_arg2(v1, v2)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_arm_op_less16_u cmd/compile/internal/ssa.rewriteValueARM_OpLess16U
function rewrite_value_arm_op_less16_u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARM_LESS_THAN_U)
        let mutable v0 = b.new_value0(v.pos, OP_ARMCMP, types::type_flags)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT16TO32, typ.u_int32)
        v1.add_arg(x)
        let mutable v2 = b.new_value0(v.pos, OP_ZERO_EXT16TO32, typ.u_int32)
        v2.add_arg(y)
        v0.add_arg2(v1, v2)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_arm_op_less32 cmd/compile/internal/ssa.rewriteValueARM_OpLess32
function rewrite_value_arm_op_less32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARM_LESS_THAN)
        let mutable v0 = b.new_value0(v.pos, OP_ARMCMP, types::type_flags)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_arm_op_less32_f cmd/compile/internal/ssa.rewriteValueARM_OpLess32F
function rewrite_value_arm_op_less32_f(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARM_GREATER_THAN)
        let mutable v0 = b.new_value0(v.pos, OP_ARMCMPF, types::type_flags)
        v0.add_arg2(y, x)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_arm_op_less32_u cmd/compile/internal/ssa.rewriteValueARM_OpLess32U
function rewrite_value_arm_op_less32_u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARM_LESS_THAN_U)
        let mutable v0 = b.new_value0(v.pos, OP_ARMCMP, types::type_flags)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_arm_op_less64_f cmd/compile/internal/ssa.rewriteValueARM_OpLess64F
function rewrite_value_arm_op_less64_f(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARM_GREATER_THAN)
        let mutable v0 = b.new_value0(v.pos, OP_ARMCMPD, types::type_flags)
        v0.add_arg2(y, x)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_arm_op_less8 cmd/compile/internal/ssa.rewriteValueARM_OpLess8
function rewrite_value_arm_op_less8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARM_LESS_THAN)
        let mutable v0 = b.new_value0(v.pos, OP_ARMCMP, types::type_flags)
        let mutable v1 = b.new_value0(v.pos, OP_SIGN_EXT8TO32, typ.int32)
        v1.add_arg(x)
        let mutable v2 = b.new_value0(v.pos, OP_SIGN_EXT8TO32, typ.int32)
        v2.add_arg(y)
        v0.add_arg2(v1, v2)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_arm_op_less8_u cmd/compile/internal/ssa.rewriteValueARM_OpLess8U
function rewrite_value_arm_op_less8_u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARM_LESS_THAN_U)
        let mutable v0 = b.new_value0(v.pos, OP_ARMCMP, types::type_flags)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT8TO32, typ.u_int32)
        v1.add_arg(x)
        let mutable v2 = b.new_value0(v.pos, OP_ZERO_EXT8TO32, typ.u_int32)
        v2.add_arg(y)
        v0.add_arg2(v1, v2)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_arm_op_load cmd/compile/internal/ssa.rewriteValueARM_OpLoad
function rewrite_value_arm_op_load(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let mutable t = v.type
        let ptr = v_0
        let mem = v_1
        if not t.is_boolean() {
            break
        }
        v.reset(OP_ARMMOVB_ULOAD)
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
        v.reset(OP_ARMMOV_BLOAD)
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
        v.reset(OP_ARMMOVB_ULOAD)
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
        v.reset(OP_ARMMOV_HLOAD)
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
        v.reset(OP_ARMMOVH_ULOAD)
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
        v.reset(OP_ARMMOV_WLOAD)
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
        v.reset(OP_ARMMOV_FLOAD)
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
        v.reset(OP_ARMMOV_DLOAD)
        v.add_arg2(ptr, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_local_addr cmd/compile/internal/ssa.rewriteValueARM_OpLocalAddr
function rewrite_value_arm_op_local_addr(mutable v: &Value) -> boolean {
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
        v.reset(OP_ARMMOV_WADDR)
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
        v.reset(OP_ARMMOV_WADDR)
        v.aux = sym_to_aux(sym)
        v.add_arg(base)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_lsh16x16 cmd/compile/internal/ssa.rewriteValueARM_OpLsh16x16
function rewrite_value_arm_op_lsh16x16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARMCMOVWH_SCONST)
        v.aux_int = int32_to_aux_int(0)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSLL, x.type)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT16TO32, typ.u_int32)
        v1.add_arg(y)
        v0.add_arg2(x, v1)
        let mutable v2 = b.new_value0(v.pos, OP_ARMCM_PCONST, types::type_flags)
        v2.aux_int = int32_to_aux_int(256)
        v2.add_arg(v1)
        v.add_arg2(v0, v2)
        return true
    }
}

//go:linkname rewrite_value_arm_op_lsh16x32 cmd/compile/internal/ssa.rewriteValueARM_OpLsh16x32
function rewrite_value_arm_op_lsh16x32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARMCMOVWH_SCONST)
        v.aux_int = int32_to_aux_int(0)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSLL, x.type)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_ARMCM_PCONST, types::type_flags)
        v1.aux_int = int32_to_aux_int(256)
        v1.add_arg(y)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_arm_op_lsh16x64 cmd/compile/internal/ssa.rewriteValueARM_OpLsh16x64
function rewrite_value_arm_op_lsh16x64(mutable v: &Value) -> boolean {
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
        v.reset(OP_ARMSL_LCONST)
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

//go:linkname rewrite_value_arm_op_lsh16x8 cmd/compile/internal/ssa.rewriteValueARM_OpLsh16x8
function rewrite_value_arm_op_lsh16x8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARMSLL)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT8TO32, typ.u_int32)
        v0.add_arg(y)
        v.add_arg2(x, v0)
        return true
    }
}

//go:linkname rewrite_value_arm_op_lsh32x16 cmd/compile/internal/ssa.rewriteValueARM_OpLsh32x16
function rewrite_value_arm_op_lsh32x16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARMCMOVWH_SCONST)
        v.aux_int = int32_to_aux_int(0)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSLL, x.type)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT16TO32, typ.u_int32)
        v1.add_arg(y)
        v0.add_arg2(x, v1)
        let mutable v2 = b.new_value0(v.pos, OP_ARMCM_PCONST, types::type_flags)
        v2.aux_int = int32_to_aux_int(256)
        v2.add_arg(v1)
        v.add_arg2(v0, v2)
        return true
    }
}

//go:linkname rewrite_value_arm_op_lsh32x32 cmd/compile/internal/ssa.rewriteValueARM_OpLsh32x32
function rewrite_value_arm_op_lsh32x32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARMCMOVWH_SCONST)
        v.aux_int = int32_to_aux_int(0)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSLL, x.type)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_ARMCM_PCONST, types::type_flags)
        v1.aux_int = int32_to_aux_int(256)
        v1.add_arg(y)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_arm_op_lsh32x64 cmd/compile/internal/ssa.rewriteValueARM_OpLsh32x64
function rewrite_value_arm_op_lsh32x64(mutable v: &Value) -> boolean {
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
        v.reset(OP_ARMSL_LCONST)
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

//go:linkname rewrite_value_arm_op_lsh32x8 cmd/compile/internal/ssa.rewriteValueARM_OpLsh32x8
function rewrite_value_arm_op_lsh32x8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARMSLL)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT8TO32, typ.u_int32)
        v0.add_arg(y)
        v.add_arg2(x, v0)
        return true
    }
}

//go:linkname rewrite_value_arm_op_lsh8x16 cmd/compile/internal/ssa.rewriteValueARM_OpLsh8x16
function rewrite_value_arm_op_lsh8x16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARMCMOVWH_SCONST)
        v.aux_int = int32_to_aux_int(0)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSLL, x.type)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT16TO32, typ.u_int32)
        v1.add_arg(y)
        v0.add_arg2(x, v1)
        let mutable v2 = b.new_value0(v.pos, OP_ARMCM_PCONST, types::type_flags)
        v2.aux_int = int32_to_aux_int(256)
        v2.add_arg(v1)
        v.add_arg2(v0, v2)
        return true
    }
}

//go:linkname rewrite_value_arm_op_lsh8x32 cmd/compile/internal/ssa.rewriteValueARM_OpLsh8x32
function rewrite_value_arm_op_lsh8x32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARMCMOVWH_SCONST)
        v.aux_int = int32_to_aux_int(0)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSLL, x.type)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_ARMCM_PCONST, types::type_flags)
        v1.aux_int = int32_to_aux_int(256)
        v1.add_arg(y)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_arm_op_lsh8x64 cmd/compile/internal/ssa.rewriteValueARM_OpLsh8x64
function rewrite_value_arm_op_lsh8x64(mutable v: &Value) -> boolean {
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
        v.reset(OP_ARMSL_LCONST)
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

//go:linkname rewrite_value_arm_op_lsh8x8 cmd/compile/internal/ssa.rewriteValueARM_OpLsh8x8
function rewrite_value_arm_op_lsh8x8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARMSLL)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT8TO32, typ.u_int32)
        v0.add_arg(y)
        v.add_arg2(x, v0)
        return true
    }
}

//go:linkname rewrite_value_arm_op_mod16 cmd/compile/internal/ssa.rewriteValueARM_OpMod16
function rewrite_value_arm_op_mod16(mutable v: &Value) -> boolean {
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

//go:linkname rewrite_value_arm_op_mod16u cmd/compile/internal/ssa.rewriteValueARM_OpMod16u
function rewrite_value_arm_op_mod16u(mutable v: &Value) -> boolean {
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

//go:linkname rewrite_value_arm_op_mod32 cmd/compile/internal/ssa.rewriteValueARM_OpMod32
function rewrite_value_arm_op_mod32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARMSUB)
        let mutable v0 = b.new_value0(v.pos, OP_ARMXOR, typ.u_int32)
        let mutable v1 = b.new_value0(v.pos, OP_SELECT1, typ.u_int32)
        let mutable v2 = b.new_value0(v.pos, OP_ARMCAL_LUDIV, types::new_tuple(typ.u_int32, typ.u_int32))
        let mutable v3 = b.new_value0(v.pos, OP_ARMSUB, typ.u_int32)
        let mutable v4 = b.new_value0(v.pos, OP_ARMXOR, typ.u_int32)
        let mutable v5 = b.new_value0(v.pos, OP_SIGNMASK, typ.int32)
        v5.add_arg(x)
        v4.add_arg2(x, v5)
        v3.add_arg2(v4, v5)
        let mutable v6 = b.new_value0(v.pos, OP_ARMSUB, typ.u_int32)
        let mutable v7 = b.new_value0(v.pos, OP_ARMXOR, typ.u_int32)
        let mutable v8 = b.new_value0(v.pos, OP_SIGNMASK, typ.int32)
        v8.add_arg(y)
        v7.add_arg2(y, v8)
        v6.add_arg2(v7, v8)
        v2.add_arg2(v3, v6)
        v1.add_arg(v2)
        v0.add_arg2(v1, v5)
        v.add_arg2(v0, v5)
        return true
    }
}

//go:linkname rewrite_value_arm_op_mod32u cmd/compile/internal/ssa.rewriteValueARM_OpMod32u
function rewrite_value_arm_op_mod32u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_SELECT1)
        v.type = typ.u_int32
        let mutable v0 = b.new_value0(v.pos, OP_ARMCAL_LUDIV, types::new_tuple(typ.u_int32, typ.u_int32))
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_arm_op_mod8 cmd/compile/internal/ssa.rewriteValueARM_OpMod8
function rewrite_value_arm_op_mod8(mutable v: &Value) -> boolean {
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

//go:linkname rewrite_value_arm_op_mod8u cmd/compile/internal/ssa.rewriteValueARM_OpMod8u
function rewrite_value_arm_op_mod8u(mutable v: &Value) -> boolean {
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

//go:linkname rewrite_value_arm_op_move cmd/compile/internal/ssa.rewriteValueARM_OpMove
function rewrite_value_arm_op_move(mutable v: &Value) -> boolean {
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
        v.reset(OP_ARMMOV_BSTORE)
        let mutable v0 = b.new_value0(v.pos, OP_ARMMOVB_ULOAD, typ.u_int8)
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
        v.reset(OP_ARMMOV_HSTORE)
        let mutable v0 = b.new_value0(v.pos, OP_ARMMOVH_ULOAD, typ.u_int16)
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
        v.reset(OP_ARMMOV_BSTORE)
        v.aux_int = int32_to_aux_int(1)
        let mutable v0 = b.new_value0(v.pos, OP_ARMMOVB_ULOAD, typ.u_int8)
        v0.aux_int = int32_to_aux_int(1)
        v0.add_arg2(src, mem)
        let mutable v1 = b.new_value0(v.pos, OP_ARMMOV_BSTORE, types::type_mem)
        let mutable v2 = b.new_value0(v.pos, OP_ARMMOVB_ULOAD, typ.u_int8)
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
        v.reset(OP_ARMMOV_WSTORE)
        let mutable v0 = b.new_value0(v.pos, OP_ARMMOV_WLOAD, typ.u_int32)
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
        v.reset(OP_ARMMOV_HSTORE)
        v.aux_int = int32_to_aux_int(2)
        let mutable v0 = b.new_value0(v.pos, OP_ARMMOVH_ULOAD, typ.u_int16)
        v0.aux_int = int32_to_aux_int(2)
        v0.add_arg2(src, mem)
        let mutable v1 = b.new_value0(v.pos, OP_ARMMOV_HSTORE, types::type_mem)
        let mutable v2 = b.new_value0(v.pos, OP_ARMMOVH_ULOAD, typ.u_int16)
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
        v.reset(OP_ARMMOV_BSTORE)
        v.aux_int = int32_to_aux_int(3)
        let mutable v0 = b.new_value0(v.pos, OP_ARMMOVB_ULOAD, typ.u_int8)
        v0.aux_int = int32_to_aux_int(3)
        v0.add_arg2(src, mem)
        let mutable v1 = b.new_value0(v.pos, OP_ARMMOV_BSTORE, types::type_mem)
        v1.aux_int = int32_to_aux_int(2)
        let mutable v2 = b.new_value0(v.pos, OP_ARMMOVB_ULOAD, typ.u_int8)
        v2.aux_int = int32_to_aux_int(2)
        v2.add_arg2(src, mem)
        let mutable v3 = b.new_value0(v.pos, OP_ARMMOV_BSTORE, types::type_mem)
        v3.aux_int = int32_to_aux_int(1)
        let mutable v4 = b.new_value0(v.pos, OP_ARMMOVB_ULOAD, typ.u_int8)
        v4.aux_int = int32_to_aux_int(1)
        v4.add_arg2(src, mem)
        let mutable v5 = b.new_value0(v.pos, OP_ARMMOV_BSTORE, types::type_mem)
        let mutable v6 = b.new_value0(v.pos, OP_ARMMOVB_ULOAD, typ.u_int8)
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
        v.reset(OP_ARMMOV_BSTORE)
        v.aux_int = int32_to_aux_int(2)
        let mutable v0 = b.new_value0(v.pos, OP_ARMMOVB_ULOAD, typ.u_int8)
        v0.aux_int = int32_to_aux_int(2)
        v0.add_arg2(src, mem)
        let mutable v1 = b.new_value0(v.pos, OP_ARMMOV_BSTORE, types::type_mem)
        v1.aux_int = int32_to_aux_int(1)
        let mutable v2 = b.new_value0(v.pos, OP_ARMMOVB_ULOAD, typ.u_int8)
        v2.aux_int = int32_to_aux_int(1)
        v2.add_arg2(src, mem)
        let mutable v3 = b.new_value0(v.pos, OP_ARMMOV_BSTORE, types::type_mem)
        let mutable v4 = b.new_value0(v.pos, OP_ARMMOVB_ULOAD, typ.u_int8)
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
        if not (s % 4 == 0 and s > 4 and s <= 512 and t.alignment() % 4 == 0 and log_large_copy_inner(v, s)) {
            break
        }
        v.reset(OP_ARMDUFFCOPY)
        v.aux_int = int64_to_aux_int(8 * (128 - s / 4))
        v.add_arg3(dst, src, mem)
        return true
    }
    loop {
        let s = aux_int_to_int64(v.aux_int)
        let mutable t = aux_to_type(v.aux)
        let dst = v_0
        let src = v_1
        let mem = v_2
        if not ((s > 512 or t.alignment() % 4 != 0) and log_large_copy_inner(v, s)) {
            break
        }
        v.reset(OP_ARM_LOWERED_MOVE)
        v.aux_int = int64_to_aux_int(t.alignment())
        let mutable v0 = b.new_value0(v.pos, OP_ARMAD_DCONST, src.type)
        v0.aux_int = int32_to_aux_int((s - move_size(t.alignment(), config)) as int32)
        v0.add_arg(src)
        v.add_arg4(dst, src, v0, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_neg16 cmd/compile/internal/ssa.rewriteValueARM_OpNeg16
function rewrite_value_arm_op_neg16(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let x = v_0
        v.reset(OP_ARMRS_BCONST)
        v.aux_int = int32_to_aux_int(0)
        v.add_arg(x)
        return true
    }
}

//go:linkname rewrite_value_arm_op_neg32 cmd/compile/internal/ssa.rewriteValueARM_OpNeg32
function rewrite_value_arm_op_neg32(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let x = v_0
        v.reset(OP_ARMRS_BCONST)
        v.aux_int = int32_to_aux_int(0)
        v.add_arg(x)
        return true
    }
}

//go:linkname rewrite_value_arm_op_neg8 cmd/compile/internal/ssa.rewriteValueARM_OpNeg8
function rewrite_value_arm_op_neg8(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let x = v_0
        v.reset(OP_ARMRS_BCONST)
        v.aux_int = int32_to_aux_int(0)
        v.add_arg(x)
        return true
    }
}

//go:linkname rewrite_value_arm_op_neq16 cmd/compile/internal/ssa.rewriteValueARM_OpNeq16
function rewrite_value_arm_op_neq16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARM_NOT_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_ARMCMP, types::type_flags)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT16TO32, typ.u_int32)
        v1.add_arg(x)
        let mutable v2 = b.new_value0(v.pos, OP_ZERO_EXT16TO32, typ.u_int32)
        v2.add_arg(y)
        v0.add_arg2(v1, v2)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_arm_op_neq32 cmd/compile/internal/ssa.rewriteValueARM_OpNeq32
function rewrite_value_arm_op_neq32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARM_NOT_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_ARMCMP, types::type_flags)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_arm_op_neq32_f cmd/compile/internal/ssa.rewriteValueARM_OpNeq32F
function rewrite_value_arm_op_neq32_f(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARM_NOT_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_ARMCMPF, types::type_flags)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_arm_op_neq64_f cmd/compile/internal/ssa.rewriteValueARM_OpNeq64F
function rewrite_value_arm_op_neq64_f(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARM_NOT_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_ARMCMPD, types::type_flags)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_arm_op_neq8 cmd/compile/internal/ssa.rewriteValueARM_OpNeq8
function rewrite_value_arm_op_neq8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARM_NOT_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_ARMCMP, types::type_flags)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT8TO32, typ.u_int32)
        v1.add_arg(x)
        let mutable v2 = b.new_value0(v.pos, OP_ZERO_EXT8TO32, typ.u_int32)
        v2.add_arg(y)
        v0.add_arg2(v1, v2)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_arm_op_neq_ptr cmd/compile/internal/ssa.rewriteValueARM_OpNeqPtr
function rewrite_value_arm_op_neq_ptr(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARM_NOT_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_ARMCMP, types::type_flags)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_arm_op_not cmd/compile/internal/ssa.rewriteValueARM_OpNot
function rewrite_value_arm_op_not(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let x = v_0
        v.reset(OP_ARMXO_RCONST)
        v.aux_int = int32_to_aux_int(1)
        v.add_arg(x)
        return true
    }
}

//go:linkname rewrite_value_arm_op_off_ptr cmd/compile/internal/ssa.rewriteValueARM_OpOffPtr
function rewrite_value_arm_op_off_ptr(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let off = aux_int_to_int64(v.aux_int)
        let ptr = v_0
        if ptr.op != OP_SP {
            break
        }
        v.reset(OP_ARMMOV_WADDR)
        v.aux_int = int32_to_aux_int(off as int32)
        v.add_arg(ptr)
        return true
    }
    loop {
        let off = aux_int_to_int64(v.aux_int)
        let ptr = v_0
        v.reset(OP_ARMAD_DCONST)
        v.aux_int = int32_to_aux_int(off as int32)
        v.add_arg(ptr)
        return true
    }
}

//go:linkname rewrite_value_arm_op_rotate_left16 cmd/compile/internal/ssa.rewriteValueARM_OpRotateLeft16
function rewrite_value_arm_op_rotate_left16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let x = v_0
        if v_1.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        v.reset(OP_OR16)
        let mutable v0 = b.new_value0(v.pos, OP_LSH16X32, t)
        let mutable v1 = b.new_value0(v.pos, OP_ARMMOV_WCONST, typ.u_int32)
        v1.aux_int = int32_to_aux_int(c & 15)
        v0.add_arg2(x, v1)
        let mutable v2 = b.new_value0(v.pos, OP_RSH16_UX32, t)
        let mutable v3 = b.new_value0(v.pos, OP_ARMMOV_WCONST, typ.u_int32)
        v3.aux_int = int32_to_aux_int(-c & 15)
        v2.add_arg2(x, v3)
        v.add_arg2(v0, v2)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_rotate_left32 cmd/compile/internal/ssa.rewriteValueARM_OpRotateLeft32
function rewrite_value_arm_op_rotate_left32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARMSRR)
        let mutable v0 = b.new_value0(v.pos, OP_ARMRS_BCONST, y.type)
        v0.aux_int = int32_to_aux_int(0)
        v0.add_arg(y)
        v.add_arg2(x, v0)
        return true
    }
}

//go:linkname rewrite_value_arm_op_rotate_left8 cmd/compile/internal/ssa.rewriteValueARM_OpRotateLeft8
function rewrite_value_arm_op_rotate_left8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let x = v_0
        if v_1.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        v.reset(OP_OR8)
        let mutable v0 = b.new_value0(v.pos, OP_LSH8X32, t)
        let mutable v1 = b.new_value0(v.pos, OP_ARMMOV_WCONST, typ.u_int32)
        v1.aux_int = int32_to_aux_int(c & 7)
        v0.add_arg2(x, v1)
        let mutable v2 = b.new_value0(v.pos, OP_RSH8_UX32, t)
        let mutable v3 = b.new_value0(v.pos, OP_ARMMOV_WCONST, typ.u_int32)
        v3.aux_int = int32_to_aux_int(-c & 7)
        v2.add_arg2(x, v3)
        v.add_arg2(v0, v2)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_rsh16_ux16 cmd/compile/internal/ssa.rewriteValueARM_OpRsh16Ux16
function rewrite_value_arm_op_rsh16_ux16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARMCMOVWH_SCONST)
        v.aux_int = int32_to_aux_int(0)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSRL, x.type)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT16TO32, typ.u_int32)
        v1.add_arg(x)
        let mutable v2 = b.new_value0(v.pos, OP_ZERO_EXT16TO32, typ.u_int32)
        v2.add_arg(y)
        v0.add_arg2(v1, v2)
        let mutable v3 = b.new_value0(v.pos, OP_ARMCM_PCONST, types::type_flags)
        v3.aux_int = int32_to_aux_int(256)
        v3.add_arg(v2)
        v.add_arg2(v0, v3)
        return true
    }
}

//go:linkname rewrite_value_arm_op_rsh16_ux32 cmd/compile/internal/ssa.rewriteValueARM_OpRsh16Ux32
function rewrite_value_arm_op_rsh16_ux32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARMCMOVWH_SCONST)
        v.aux_int = int32_to_aux_int(0)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSRL, x.type)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT16TO32, typ.u_int32)
        v1.add_arg(x)
        v0.add_arg2(v1, y)
        let mutable v2 = b.new_value0(v.pos, OP_ARMCM_PCONST, types::type_flags)
        v2.aux_int = int32_to_aux_int(256)
        v2.add_arg(y)
        v.add_arg2(v0, v2)
        return true
    }
}

//go:linkname rewrite_value_arm_op_rsh16_ux64 cmd/compile/internal/ssa.rewriteValueARM_OpRsh16Ux64
function rewrite_value_arm_op_rsh16_ux64(mutable v: &Value) -> boolean {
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
        if not (c as uint64 < 16) {
            break
        }
        v.reset(OP_ARMSR_LCONST)
        v.aux_int = int32_to_aux_int((c + 16) as int32)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSL_LCONST, typ.u_int32)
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
        if not (c as uint64 >= 16) {
            break
        }
        v.reset(OP_CONST16)
        v.aux_int = int16_to_aux_int(0)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_rsh16_ux8 cmd/compile/internal/ssa.rewriteValueARM_OpRsh16Ux8
function rewrite_value_arm_op_rsh16_ux8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARMSRL)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT16TO32, typ.u_int32)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT8TO32, typ.u_int32)
        v1.add_arg(y)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_arm_op_rsh16x16 cmd/compile/internal/ssa.rewriteValueARM_OpRsh16x16
function rewrite_value_arm_op_rsh16x16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARMSR_ACOND)
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT16TO32, typ.int32)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT16TO32, typ.u_int32)
        v1.add_arg(y)
        let mutable v2 = b.new_value0(v.pos, OP_ARMCM_PCONST, types::type_flags)
        v2.aux_int = int32_to_aux_int(256)
        v2.add_arg(v1)
        v.add_arg3(v0, v1, v2)
        return true
    }
}

//go:linkname rewrite_value_arm_op_rsh16x32 cmd/compile/internal/ssa.rewriteValueARM_OpRsh16x32
function rewrite_value_arm_op_rsh16x32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARMSR_ACOND)
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT16TO32, typ.int32)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_ARMCM_PCONST, types::type_flags)
        v1.aux_int = int32_to_aux_int(256)
        v1.add_arg(y)
        v.add_arg3(v0, y, v1)
        return true
    }
}

//go:linkname rewrite_value_arm_op_rsh16x64 cmd/compile/internal/ssa.rewriteValueARM_OpRsh16x64
function rewrite_value_arm_op_rsh16x64(mutable v: &Value) -> boolean {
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
        if not (c as uint64 < 16) {
            break
        }
        v.reset(OP_ARMSR_ACONST)
        v.aux_int = int32_to_aux_int((c + 16) as int32)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSL_LCONST, typ.u_int32)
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
        if not (c as uint64 >= 16) {
            break
        }
        v.reset(OP_ARMSR_ACONST)
        v.aux_int = int32_to_aux_int(31)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSL_LCONST, typ.u_int32)
        v0.aux_int = int32_to_aux_int(16)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_rsh16x8 cmd/compile/internal/ssa.rewriteValueARM_OpRsh16x8
function rewrite_value_arm_op_rsh16x8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARMSRA)
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT16TO32, typ.int32)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT8TO32, typ.u_int32)
        v1.add_arg(y)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_arm_op_rsh32_ux16 cmd/compile/internal/ssa.rewriteValueARM_OpRsh32Ux16
function rewrite_value_arm_op_rsh32_ux16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARMCMOVWH_SCONST)
        v.aux_int = int32_to_aux_int(0)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSRL, x.type)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT16TO32, typ.u_int32)
        v1.add_arg(y)
        v0.add_arg2(x, v1)
        let mutable v2 = b.new_value0(v.pos, OP_ARMCM_PCONST, types::type_flags)
        v2.aux_int = int32_to_aux_int(256)
        v2.add_arg(v1)
        v.add_arg2(v0, v2)
        return true
    }
}

//go:linkname rewrite_value_arm_op_rsh32_ux32 cmd/compile/internal/ssa.rewriteValueARM_OpRsh32Ux32
function rewrite_value_arm_op_rsh32_ux32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARMCMOVWH_SCONST)
        v.aux_int = int32_to_aux_int(0)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSRL, x.type)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_ARMCM_PCONST, types::type_flags)
        v1.aux_int = int32_to_aux_int(256)
        v1.add_arg(y)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_arm_op_rsh32_ux64 cmd/compile/internal/ssa.rewriteValueARM_OpRsh32Ux64
function rewrite_value_arm_op_rsh32_ux64(mutable v: &Value) -> boolean {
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
        v.reset(OP_ARMSR_LCONST)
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

//go:linkname rewrite_value_arm_op_rsh32_ux8 cmd/compile/internal/ssa.rewriteValueARM_OpRsh32Ux8
function rewrite_value_arm_op_rsh32_ux8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARMSRL)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT8TO32, typ.u_int32)
        v0.add_arg(y)
        v.add_arg2(x, v0)
        return true
    }
}

//go:linkname rewrite_value_arm_op_rsh32x16 cmd/compile/internal/ssa.rewriteValueARM_OpRsh32x16
function rewrite_value_arm_op_rsh32x16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARMSR_ACOND)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT16TO32, typ.u_int32)
        v0.add_arg(y)
        let mutable v1 = b.new_value0(v.pos, OP_ARMCM_PCONST, types::type_flags)
        v1.aux_int = int32_to_aux_int(256)
        v1.add_arg(v0)
        v.add_arg3(x, v0, v1)
        return true
    }
}

//go:linkname rewrite_value_arm_op_rsh32x32 cmd/compile/internal/ssa.rewriteValueARM_OpRsh32x32
function rewrite_value_arm_op_rsh32x32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARMSR_ACOND)
        let mutable v0 = b.new_value0(v.pos, OP_ARMCM_PCONST, types::type_flags)
        v0.aux_int = int32_to_aux_int(256)
        v0.add_arg(y)
        v.add_arg3(x, y, v0)
        return true
    }
}

//go:linkname rewrite_value_arm_op_rsh32x64 cmd/compile/internal/ssa.rewriteValueARM_OpRsh32x64
function rewrite_value_arm_op_rsh32x64(mutable v: &Value) -> boolean {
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
        v.reset(OP_ARMSR_ACONST)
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
        v.reset(OP_ARMSR_ACONST)
        v.aux_int = int32_to_aux_int(31)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_rsh32x8 cmd/compile/internal/ssa.rewriteValueARM_OpRsh32x8
function rewrite_value_arm_op_rsh32x8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARMSRA)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT8TO32, typ.u_int32)
        v0.add_arg(y)
        v.add_arg2(x, v0)
        return true
    }
}

//go:linkname rewrite_value_arm_op_rsh8_ux16 cmd/compile/internal/ssa.rewriteValueARM_OpRsh8Ux16
function rewrite_value_arm_op_rsh8_ux16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARMCMOVWH_SCONST)
        v.aux_int = int32_to_aux_int(0)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSRL, x.type)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT8TO32, typ.u_int32)
        v1.add_arg(x)
        let mutable v2 = b.new_value0(v.pos, OP_ZERO_EXT16TO32, typ.u_int32)
        v2.add_arg(y)
        v0.add_arg2(v1, v2)
        let mutable v3 = b.new_value0(v.pos, OP_ARMCM_PCONST, types::type_flags)
        v3.aux_int = int32_to_aux_int(256)
        v3.add_arg(v2)
        v.add_arg2(v0, v3)
        return true
    }
}

//go:linkname rewrite_value_arm_op_rsh8_ux32 cmd/compile/internal/ssa.rewriteValueARM_OpRsh8Ux32
function rewrite_value_arm_op_rsh8_ux32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARMCMOVWH_SCONST)
        v.aux_int = int32_to_aux_int(0)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSRL, x.type)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT8TO32, typ.u_int32)
        v1.add_arg(x)
        v0.add_arg2(v1, y)
        let mutable v2 = b.new_value0(v.pos, OP_ARMCM_PCONST, types::type_flags)
        v2.aux_int = int32_to_aux_int(256)
        v2.add_arg(y)
        v.add_arg2(v0, v2)
        return true
    }
}

//go:linkname rewrite_value_arm_op_rsh8_ux64 cmd/compile/internal/ssa.rewriteValueARM_OpRsh8Ux64
function rewrite_value_arm_op_rsh8_ux64(mutable v: &Value) -> boolean {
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
        if not (c as uint64 < 8) {
            break
        }
        v.reset(OP_ARMSR_LCONST)
        v.aux_int = int32_to_aux_int((c + 24) as int32)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSL_LCONST, typ.u_int32)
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
        if not (c as uint64 >= 8) {
            break
        }
        v.reset(OP_CONST8)
        v.aux_int = int8_to_aux_int(0)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_rsh8_ux8 cmd/compile/internal/ssa.rewriteValueARM_OpRsh8Ux8
function rewrite_value_arm_op_rsh8_ux8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARMSRL)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT8TO32, typ.u_int32)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT8TO32, typ.u_int32)
        v1.add_arg(y)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_arm_op_rsh8x16 cmd/compile/internal/ssa.rewriteValueARM_OpRsh8x16
function rewrite_value_arm_op_rsh8x16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARMSR_ACOND)
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT8TO32, typ.int32)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT16TO32, typ.u_int32)
        v1.add_arg(y)
        let mutable v2 = b.new_value0(v.pos, OP_ARMCM_PCONST, types::type_flags)
        v2.aux_int = int32_to_aux_int(256)
        v2.add_arg(v1)
        v.add_arg3(v0, v1, v2)
        return true
    }
}

//go:linkname rewrite_value_arm_op_rsh8x32 cmd/compile/internal/ssa.rewriteValueARM_OpRsh8x32
function rewrite_value_arm_op_rsh8x32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARMSR_ACOND)
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT8TO32, typ.int32)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_ARMCM_PCONST, types::type_flags)
        v1.aux_int = int32_to_aux_int(256)
        v1.add_arg(y)
        v.add_arg3(v0, y, v1)
        return true
    }
}

//go:linkname rewrite_value_arm_op_rsh8x64 cmd/compile/internal/ssa.rewriteValueARM_OpRsh8x64
function rewrite_value_arm_op_rsh8x64(mutable v: &Value) -> boolean {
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
        if not (c as uint64 < 8) {
            break
        }
        v.reset(OP_ARMSR_ACONST)
        v.aux_int = int32_to_aux_int((c + 24) as int32)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSL_LCONST, typ.u_int32)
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
        if not (c as uint64 >= 8) {
            break
        }
        v.reset(OP_ARMSR_ACONST)
        v.aux_int = int32_to_aux_int(31)
        let mutable v0 = b.new_value0(v.pos, OP_ARMSL_LCONST, typ.u_int32)
        v0.aux_int = int32_to_aux_int(24)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_rsh8x8 cmd/compile/internal/ssa.rewriteValueARM_OpRsh8x8
function rewrite_value_arm_op_rsh8x8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_ARMSRA)
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT8TO32, typ.int32)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT8TO32, typ.u_int32)
        v1.add_arg(y)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_arm_op_select0 cmd/compile/internal/ssa.rewriteValueARM_OpSelect0
function rewrite_value_arm_op_select0(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP_ARMCAL_LUDIV {
            break
        }
        _ = v_0.args[1]
        let x = v_0.args[0]
        let v_0_1 = v_0.args[1]
        if v_0_1.op != OP_ARMMOV_WCONST or aux_int_to_int32(v_0_1.aux_int) != 1 {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        if v_0.op != OP_ARMCAL_LUDIV {
            break
        }
        _ = v_0.args[1]
        let x = v_0.args[0]
        let v_0_1 = v_0.args[1]
        if v_0_1.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0_1.aux_int)
        if not is_power_of_two(c) {
            break
        }
        v.reset(OP_ARMSR_LCONST)
        v.aux_int = int32_to_aux_int(log32(c) as int32)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_ARMCAL_LUDIV {
            break
        }
        _ = v_0.args[1]
        let v_0_0 = v_0.args[0]
        if v_0_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0_0.aux_int)
        let v_0_1 = v_0.args[1]
        if v_0_1.op != OP_ARMMOV_WCONST {
            break
        }
        let d = aux_int_to_int32(v_0_1.aux_int)
        if not (d != 0) {
            break
        }
        v.reset(OP_ARMMOV_WCONST)
        v.aux_int = int32_to_aux_int(((c as uint32) / (d as uint32)) as int32)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_select1 cmd/compile/internal/ssa.rewriteValueARM_OpSelect1
function rewrite_value_arm_op_select1(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP_ARMCAL_LUDIV {
            break
        }
        _ = v_0.args[1]
        let v_0_1 = v_0.args[1]
        if v_0_1.op != OP_ARMMOV_WCONST or aux_int_to_int32(v_0_1.aux_int) != 1 {
            break
        }
        v.reset(OP_ARMMOV_WCONST)
        v.aux_int = int32_to_aux_int(0)
        return true
    }
    loop {
        if v_0.op != OP_ARMCAL_LUDIV {
            break
        }
        _ = v_0.args[1]
        let x = v_0.args[0]
        let v_0_1 = v_0.args[1]
        if v_0_1.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0_1.aux_int)
        if not is_power_of_two(c) {
            break
        }
        v.reset(OP_ARMAN_DCONST)
        v.aux_int = int32_to_aux_int(c - 1)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_ARMCAL_LUDIV {
            break
        }
        _ = v_0.args[1]
        let v_0_0 = v_0.args[0]
        if v_0_0.op != OP_ARMMOV_WCONST {
            break
        }
        let c = aux_int_to_int32(v_0_0.aux_int)
        let v_0_1 = v_0.args[1]
        if v_0_1.op != OP_ARMMOV_WCONST {
            break
        }
        let d = aux_int_to_int32(v_0_1.aux_int)
        if not (d != 0) {
            break
        }
        v.reset(OP_ARMMOV_WCONST)
        v.aux_int = int32_to_aux_int(((c as uint32) % (d as uint32)) as int32)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_signmask cmd/compile/internal/ssa.rewriteValueARM_OpSignmask
function rewrite_value_arm_op_signmask(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let x = v_0
        v.reset(OP_ARMSR_ACONST)
        v.aux_int = int32_to_aux_int(31)
        v.add_arg(x)
        return true
    }
}

//go:linkname rewrite_value_arm_op_slicemask cmd/compile/internal/ssa.rewriteValueARM_OpSlicemask
function rewrite_value_arm_op_slicemask(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let t = v.type
        let x = v_0
        v.reset(OP_ARMSR_ACONST)
        v.aux_int = int32_to_aux_int(31)
        let mutable v0 = b.new_value0(v.pos, OP_ARMRS_BCONST, t)
        v0.aux_int = int32_to_aux_int(0)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_arm_op_store cmd/compile/internal/ssa.rewriteValueARM_OpStore
function rewrite_value_arm_op_store(mutable v: &Value) -> boolean {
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
        v.reset(OP_ARMMOV_BSTORE)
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
        v.reset(OP_ARMMOV_HSTORE)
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
        v.reset(OP_ARMMOV_WSTORE)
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
        v.reset(OP_ARMMOV_FSTORE)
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
        v.reset(OP_ARMMOV_DSTORE)
        v.add_arg3(ptr, val, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_zero cmd/compile/internal/ssa.rewriteValueARM_OpZero
function rewrite_value_arm_op_zero(mutable v: &Value) -> boolean {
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
        v.reset(OP_ARMMOV_BSTORE)
        let mutable v0 = b.new_value0(v.pos, OP_ARMMOV_WCONST, typ.u_int32)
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
        v.reset(OP_ARMMOV_HSTORE)
        let mutable v0 = b.new_value0(v.pos, OP_ARMMOV_WCONST, typ.u_int32)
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
        v.reset(OP_ARMMOV_BSTORE)
        v.aux_int = int32_to_aux_int(1)
        let mutable v0 = b.new_value0(v.pos, OP_ARMMOV_WCONST, typ.u_int32)
        v0.aux_int = int32_to_aux_int(0)
        let mutable v1 = b.new_value0(v.pos, OP_ARMMOV_BSTORE, types::type_mem)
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
        v.reset(OP_ARMMOV_WSTORE)
        let mutable v0 = b.new_value0(v.pos, OP_ARMMOV_WCONST, typ.u_int32)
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
        v.reset(OP_ARMMOV_HSTORE)
        v.aux_int = int32_to_aux_int(2)
        let mutable v0 = b.new_value0(v.pos, OP_ARMMOV_WCONST, typ.u_int32)
        v0.aux_int = int32_to_aux_int(0)
        let mutable v1 = b.new_value0(v.pos, OP_ARMMOV_HSTORE, types::type_mem)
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
        v.reset(OP_ARMMOV_BSTORE)
        v.aux_int = int32_to_aux_int(3)
        let mutable v0 = b.new_value0(v.pos, OP_ARMMOV_WCONST, typ.u_int32)
        v0.aux_int = int32_to_aux_int(0)
        let mutable v1 = b.new_value0(v.pos, OP_ARMMOV_BSTORE, types::type_mem)
        v1.aux_int = int32_to_aux_int(2)
        let mutable v2 = b.new_value0(v.pos, OP_ARMMOV_BSTORE, types::type_mem)
        v2.aux_int = int32_to_aux_int(1)
        let mutable v3 = b.new_value0(v.pos, OP_ARMMOV_BSTORE, types::type_mem)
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
        v.reset(OP_ARMMOV_BSTORE)
        v.aux_int = int32_to_aux_int(2)
        let mutable v0 = b.new_value0(v.pos, OP_ARMMOV_WCONST, typ.u_int32)
        v0.aux_int = int32_to_aux_int(0)
        let mutable v1 = b.new_value0(v.pos, OP_ARMMOV_BSTORE, types::type_mem)
        v1.aux_int = int32_to_aux_int(1)
        let mutable v2 = b.new_value0(v.pos, OP_ARMMOV_BSTORE, types::type_mem)
        v2.aux_int = int32_to_aux_int(0)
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
        if not (s % 4 == 0 and s > 4 and s <= 512 and t.alignment() % 4 == 0) {
            break
        }
        v.reset(OP_ARMDUFFZERO)
        v.aux_int = int64_to_aux_int(4 * (128 - s / 4))
        let mutable v0 = b.new_value0(v.pos, OP_ARMMOV_WCONST, typ.u_int32)
        v0.aux_int = int32_to_aux_int(0)
        v.add_arg3(ptr, v0, mem)
        return true
    }
    loop {
        let s = aux_int_to_int64(v.aux_int)
        let mutable t = aux_to_type(v.aux)
        let ptr = v_0
        let mem = v_1
        if not (s > 512 or t.alignment() % 4 != 0) {
            break
        }
        v.reset(OP_ARM_LOWERED_ZERO)
        v.aux_int = int64_to_aux_int(t.alignment())
        let mutable v0 = b.new_value0(v.pos, OP_ARMAD_DCONST, ptr.type)
        v0.aux_int = int32_to_aux_int((s - move_size(t.alignment(), config)) as int32)
        v0.add_arg(ptr)
        let mutable v1 = b.new_value0(v.pos, OP_ARMMOV_WCONST, typ.u_int32)
        v1.aux_int = int32_to_aux_int(0)
        v.add_arg4(ptr, v0, v1, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm_op_zeromask cmd/compile/internal/ssa.rewriteValueARM_OpZeromask
function rewrite_value_arm_op_zeromask(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        v.reset(OP_ARMSR_ACONST)
        v.aux_int = int32_to_aux_int(31)
        let mutable v0 = b.new_value0(v.pos, OP_ARMRS_BSHIFT_RL, typ.int32)
        v0.aux_int = int32_to_aux_int(1)
        v0.add_arg2(x, x)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_block_arm cmd/compile/internal/ssa.rewriteBlockARM
function rewrite_block_arm(mutable b: &Block) -> boolean {
    when b.kind is {
        BLOCK_ARMEQ => {
            while b.controls[0].op == OP_ARM_FLAG_CONSTANT {
                let v_0 = b.controls[0]
                let fc = aux_int_to_flag_constant(v_0.aux_int)
                if not fc.eq() {
                    break
                }
                b.reset(BLOCK_FIRST)
                return true
            }
            while b.controls[0].op == OP_ARM_FLAG_CONSTANT {
                let v_0 = b.controls[0]
                let fc = aux_int_to_flag_constant(v_0.aux_int)
                if not (not fc.eq()) {
                    break
                }
                b.reset(BLOCK_FIRST)
                b.swap_successors()
                return true
            }
            while b.controls[0].op == OP_ARM_INVERT_FLAGS {
                let v_0 = b.controls[0]
                let cmp = v_0.args[0]
                b.reset_with_control(BLOCK_ARMEQ, cmp)
                return true
            }
            while b.controls[0].op == OP_ARMCMP {
                let v_0 = b.controls[0]
                _ = v_0.args[1]
                let x = v_0.args[0]
                let v_0_1 = v_0.args[1]
                if v_0_1.op != OP_ARMRS_BCONST or aux_int_to_int32(v_0_1.aux_int) != 0 {
                    break
                }
                let y = v_0_1.args[0]
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMCMN, types::type_flags)
                v0.add_arg2(x, y)
                b.reset_with_control(BLOCK_ARMEQ, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCMN {
                let v_0 = b.controls[0]
                _ = v_0.args[1]
                let mutable v_0_0 = v_0.args[0]
                let mutable v_0_1 = v_0.args[1]
                {
                    let mutable i0 = 0
                    while i0 <= 1 {
                        let x = v_0_0
                        if v_0_1.op != OP_ARMRS_BCONST or aux_int_to_int32(v_0_1.aux_int) != 0 {
                            (i0, v_0_0, v_0_1) = (i0 + 1, v_0_1, v_0_0)
                            continue
                        }
                        let y = v_0_1.args[0]
                        let mutable v0 = b.new_value0(v_0.pos, OP_ARMCMP, types::type_flags)
                        v0.add_arg2(x, y)
                        b.reset_with_control(BLOCK_ARMEQ, v0)
                        return true
                        (i0, v_0_0, v_0_1) = (i0 + 1, v_0_1, v_0_0)
                    }
                }
                break
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMSUB {
                    break
                }
                let y = l.args[1]
                let x = l.args[0]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMCMP, types::type_flags)
                v0.add_arg2(x, y)
                b.reset_with_control(BLOCK_ARMEQ, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMMULS {
                    break
                }
                let a = l.args[2]
                let x = l.args[0]
                let y = l.args[1]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMCMP, types::type_flags)
                let mutable v1 = b.new_value0(v_0.pos, OP_ARMMUL, x.type)
                v1.add_arg2(x, y)
                v0.add_arg2(a, v1)
                b.reset_with_control(BLOCK_ARMEQ, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMSU_BCONST {
                    break
                }
                let c = aux_int_to_int32(l.aux_int)
                let x = l.args[0]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMCM_PCONST, types::type_flags)
                v0.aux_int = int32_to_aux_int(c)
                v0.add_arg(x)
                b.reset_with_control(BLOCK_ARMEQ, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMSU_BSHIFT_LL {
                    break
                }
                let c = aux_int_to_int32(l.aux_int)
                let y = l.args[1]
                let x = l.args[0]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMCM_PSHIFT_LL, types::type_flags)
                v0.aux_int = int32_to_aux_int(c)
                v0.add_arg2(x, y)
                b.reset_with_control(BLOCK_ARMEQ, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMSU_BSHIFT_RL {
                    break
                }
                let c = aux_int_to_int32(l.aux_int)
                let y = l.args[1]
                let x = l.args[0]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMCM_PSHIFT_RL, types::type_flags)
                v0.aux_int = int32_to_aux_int(c)
                v0.add_arg2(x, y)
                b.reset_with_control(BLOCK_ARMEQ, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMSU_BSHIFT_RA {
                    break
                }
                let c = aux_int_to_int32(l.aux_int)
                let y = l.args[1]
                let x = l.args[0]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMCM_PSHIFT_RA, types::type_flags)
                v0.aux_int = int32_to_aux_int(c)
                v0.add_arg2(x, y)
                b.reset_with_control(BLOCK_ARMEQ, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMSU_BSHIFT_L_LREG {
                    break
                }
                let z = l.args[2]
                let x = l.args[0]
                let y = l.args[1]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMCM_PSHIFT_L_LREG, types::type_flags)
                v0.add_arg3(x, y, z)
                b.reset_with_control(BLOCK_ARMEQ, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMSU_BSHIFT_R_LREG {
                    break
                }
                let z = l.args[2]
                let x = l.args[0]
                let y = l.args[1]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMCM_PSHIFT_R_LREG, types::type_flags)
                v0.add_arg3(x, y, z)
                b.reset_with_control(BLOCK_ARMEQ, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMSU_BSHIFT_R_AREG {
                    break
                }
                let z = l.args[2]
                let x = l.args[0]
                let y = l.args[1]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMCM_PSHIFT_R_AREG, types::type_flags)
                v0.add_arg3(x, y, z)
                b.reset_with_control(BLOCK_ARMEQ, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMADD {
                    break
                }
                _ = l.args[1]
                let mutable l_0 = l.args[0]
                let mutable l_1 = l.args[1]
                {
                    let mutable i0 = 0
                    while i0 <= 1 {
                        let x = l_0
                        let y = l_1
                        if not (l.uses == 1) {
                            (i0, l_0, l_1) = (i0 + 1, l_1, l_0)
                            continue
                        }
                        let mutable v0 = b.new_value0(v_0.pos, OP_ARMCMN, types::type_flags)
                        v0.add_arg2(x, y)
                        b.reset_with_control(BLOCK_ARMEQ, v0)
                        return true
                        (i0, l_0, l_1) = (i0 + 1, l_1, l_0)
                    }
                }
                break
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMMULA {
                    break
                }
                let a = l.args[2]
                let x = l.args[0]
                let y = l.args[1]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMCMN, types::type_flags)
                let mutable v1 = b.new_value0(v_0.pos, OP_ARMMUL, x.type)
                v1.add_arg2(x, y)
                v0.add_arg2(a, v1)
                b.reset_with_control(BLOCK_ARMEQ, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMAD_DCONST {
                    break
                }
                let c = aux_int_to_int32(l.aux_int)
                let x = l.args[0]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMCM_NCONST, types::type_flags)
                v0.aux_int = int32_to_aux_int(c)
                v0.add_arg(x)
                b.reset_with_control(BLOCK_ARMEQ, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMAD_DSHIFT_LL {
                    break
                }
                let c = aux_int_to_int32(l.aux_int)
                let y = l.args[1]
                let x = l.args[0]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMCM_NSHIFT_LL, types::type_flags)
                v0.aux_int = int32_to_aux_int(c)
                v0.add_arg2(x, y)
                b.reset_with_control(BLOCK_ARMEQ, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMAD_DSHIFT_RL {
                    break
                }
                let c = aux_int_to_int32(l.aux_int)
                let y = l.args[1]
                let x = l.args[0]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMCM_NSHIFT_RL, types::type_flags)
                v0.aux_int = int32_to_aux_int(c)
                v0.add_arg2(x, y)
                b.reset_with_control(BLOCK_ARMEQ, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMAD_DSHIFT_RA {
                    break
                }
                let c = aux_int_to_int32(l.aux_int)
                let y = l.args[1]
                let x = l.args[0]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMCM_NSHIFT_RA, types::type_flags)
                v0.aux_int = int32_to_aux_int(c)
                v0.add_arg2(x, y)
                b.reset_with_control(BLOCK_ARMEQ, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMAD_DSHIFT_L_LREG {
                    break
                }
                let z = l.args[2]
                let x = l.args[0]
                let y = l.args[1]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMCM_NSHIFT_L_LREG, types::type_flags)
                v0.add_arg3(x, y, z)
                b.reset_with_control(BLOCK_ARMEQ, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMAD_DSHIFT_R_LREG {
                    break
                }
                let z = l.args[2]
                let x = l.args[0]
                let y = l.args[1]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMCM_NSHIFT_R_LREG, types::type_flags)
                v0.add_arg3(x, y, z)
                b.reset_with_control(BLOCK_ARMEQ, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMAD_DSHIFT_R_AREG {
                    break
                }
                let z = l.args[2]
                let x = l.args[0]
                let y = l.args[1]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMCM_NSHIFT_R_AREG, types::type_flags)
                v0.add_arg3(x, y, z)
                b.reset_with_control(BLOCK_ARMEQ, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMAND {
                    break
                }
                _ = l.args[1]
                let mutable l_0 = l.args[0]
                let mutable l_1 = l.args[1]
                {
                    let mutable i0 = 0
                    while i0 <= 1 {
                        let x = l_0
                        let y = l_1
                        if not (l.uses == 1) {
                            (i0, l_0, l_1) = (i0 + 1, l_1, l_0)
                            continue
                        }
                        let mutable v0 = b.new_value0(v_0.pos, OP_ARMTST, types::type_flags)
                        v0.add_arg2(x, y)
                        b.reset_with_control(BLOCK_ARMEQ, v0)
                        return true
                        (i0, l_0, l_1) = (i0 + 1, l_1, l_0)
                    }
                }
                break
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMAN_DCONST {
                    break
                }
                let c = aux_int_to_int32(l.aux_int)
                let x = l.args[0]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMTS_TCONST, types::type_flags)
                v0.aux_int = int32_to_aux_int(c)
                v0.add_arg(x)
                b.reset_with_control(BLOCK_ARMEQ, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMAN_DSHIFT_LL {
                    break
                }
                let c = aux_int_to_int32(l.aux_int)
                let y = l.args[1]
                let x = l.args[0]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMTS_TSHIFT_LL, types::type_flags)
                v0.aux_int = int32_to_aux_int(c)
                v0.add_arg2(x, y)
                b.reset_with_control(BLOCK_ARMEQ, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMAN_DSHIFT_RL {
                    break
                }
                let c = aux_int_to_int32(l.aux_int)
                let y = l.args[1]
                let x = l.args[0]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMTS_TSHIFT_RL, types::type_flags)
                v0.aux_int = int32_to_aux_int(c)
                v0.add_arg2(x, y)
                b.reset_with_control(BLOCK_ARMEQ, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMAN_DSHIFT_RA {
                    break
                }
                let c = aux_int_to_int32(l.aux_int)
                let y = l.args[1]
                let x = l.args[0]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMTS_TSHIFT_RA, types::type_flags)
                v0.aux_int = int32_to_aux_int(c)
                v0.add_arg2(x, y)
                b.reset_with_control(BLOCK_ARMEQ, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMAN_DSHIFT_L_LREG {
                    break
                }
                let z = l.args[2]
                let x = l.args[0]
                let y = l.args[1]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMTS_TSHIFT_L_LREG, types::type_flags)
                v0.add_arg3(x, y, z)
                b.reset_with_control(BLOCK_ARMEQ, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMAN_DSHIFT_R_LREG {
                    break
                }
                let z = l.args[2]
                let x = l.args[0]
                let y = l.args[1]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMTS_TSHIFT_R_LREG, types::type_flags)
                v0.add_arg3(x, y, z)
                b.reset_with_control(BLOCK_ARMEQ, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMAN_DSHIFT_R_AREG {
                    break
                }
                let z = l.args[2]
                let x = l.args[0]
                let y = l.args[1]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMTS_TSHIFT_R_AREG, types::type_flags)
                v0.add_arg3(x, y, z)
                b.reset_with_control(BLOCK_ARMEQ, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMXOR {
                    break
                }
                _ = l.args[1]
                let mutable l_0 = l.args[0]
                let mutable l_1 = l.args[1]
                {
                    let mutable i0 = 0
                    while i0 <= 1 {
                        let x = l_0
                        let y = l_1
                        if not (l.uses == 1) {
                            (i0, l_0, l_1) = (i0 + 1, l_1, l_0)
                            continue
                        }
                        let mutable v0 = b.new_value0(v_0.pos, OP_ARMTEQ, types::type_flags)
                        v0.add_arg2(x, y)
                        b.reset_with_control(BLOCK_ARMEQ, v0)
                        return true
                        (i0, l_0, l_1) = (i0 + 1, l_1, l_0)
                    }
                }
                break
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMXO_RCONST {
                    break
                }
                let c = aux_int_to_int32(l.aux_int)
                let x = l.args[0]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMTE_QCONST, types::type_flags)
                v0.aux_int = int32_to_aux_int(c)
                v0.add_arg(x)
                b.reset_with_control(BLOCK_ARMEQ, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMXO_RSHIFT_LL {
                    break
                }
                let c = aux_int_to_int32(l.aux_int)
                let y = l.args[1]
                let x = l.args[0]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMTE_QSHIFT_LL, types::type_flags)
                v0.aux_int = int32_to_aux_int(c)
                v0.add_arg2(x, y)
                b.reset_with_control(BLOCK_ARMEQ, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMXO_RSHIFT_RL {
                    break
                }
                let c = aux_int_to_int32(l.aux_int)
                let y = l.args[1]
                let x = l.args[0]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMTE_QSHIFT_RL, types::type_flags)
                v0.aux_int = int32_to_aux_int(c)
                v0.add_arg2(x, y)
                b.reset_with_control(BLOCK_ARMEQ, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMXO_RSHIFT_RA {
                    break
                }
                let c = aux_int_to_int32(l.aux_int)
                let y = l.args[1]
                let x = l.args[0]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMTE_QSHIFT_RA, types::type_flags)
                v0.aux_int = int32_to_aux_int(c)
                v0.add_arg2(x, y)
                b.reset_with_control(BLOCK_ARMEQ, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMXO_RSHIFT_L_LREG {
                    break
                }
                let z = l.args[2]
                let x = l.args[0]
                let y = l.args[1]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMTE_QSHIFT_L_LREG, types::type_flags)
                v0.add_arg3(x, y, z)
                b.reset_with_control(BLOCK_ARMEQ, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMXO_RSHIFT_R_LREG {
                    break
                }
                let z = l.args[2]
                let x = l.args[0]
                let y = l.args[1]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMTE_QSHIFT_R_LREG, types::type_flags)
                v0.add_arg3(x, y, z)
                b.reset_with_control(BLOCK_ARMEQ, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMXO_RSHIFT_R_AREG {
                    break
                }
                let z = l.args[2]
                let x = l.args[0]
                let y = l.args[1]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMTE_QSHIFT_R_AREG, types::type_flags)
                v0.add_arg3(x, y, z)
                b.reset_with_control(BLOCK_ARMEQ, v0)
                return true
            }
        }
        BLOCK_ARMGE => {
            while b.controls[0].op == OP_ARM_FLAG_CONSTANT {
                let v_0 = b.controls[0]
                let fc = aux_int_to_flag_constant(v_0.aux_int)
                if not fc.ge() {
                    break
                }
                b.reset(BLOCK_FIRST)
                return true
            }
            while b.controls[0].op == OP_ARM_FLAG_CONSTANT {
                let v_0 = b.controls[0]
                let fc = aux_int_to_flag_constant(v_0.aux_int)
                if not (not fc.ge()) {
                    break
                }
                b.reset(BLOCK_FIRST)
                b.swap_successors()
                return true
            }
            while b.controls[0].op == OP_ARM_INVERT_FLAGS {
                let v_0 = b.controls[0]
                let cmp = v_0.args[0]
                b.reset_with_control(BLOCK_ARMLE, cmp)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMSUB {
                    break
                }
                let y = l.args[1]
                let x = l.args[0]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMCMP, types::type_flags)
                v0.add_arg2(x, y)
                b.reset_with_control(BLOCK_ARMG_ENOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMMULS {
                    break
                }
                let a = l.args[2]
                let x = l.args[0]
                let y = l.args[1]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMCMP, types::type_flags)
                let mutable v1 = b.new_value0(v_0.pos, OP_ARMMUL, x.type)
                v1.add_arg2(x, y)
                v0.add_arg2(a, v1)
                b.reset_with_control(BLOCK_ARMG_ENOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMSU_BCONST {
                    break
                }
                let c = aux_int_to_int32(l.aux_int)
                let x = l.args[0]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMCM_PCONST, types::type_flags)
                v0.aux_int = int32_to_aux_int(c)
                v0.add_arg(x)
                b.reset_with_control(BLOCK_ARMG_ENOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMSU_BSHIFT_LL {
                    break
                }
                let c = aux_int_to_int32(l.aux_int)
                let y = l.args[1]
                let x = l.args[0]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMCM_PSHIFT_LL, types::type_flags)
                v0.aux_int = int32_to_aux_int(c)
                v0.add_arg2(x, y)
                b.reset_with_control(BLOCK_ARMG_ENOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMSU_BSHIFT_RL {
                    break
                }
                let c = aux_int_to_int32(l.aux_int)
                let y = l.args[1]
                let x = l.args[0]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMCM_PSHIFT_RL, types::type_flags)
                v0.aux_int = int32_to_aux_int(c)
                v0.add_arg2(x, y)
                b.reset_with_control(BLOCK_ARMG_ENOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMSU_BSHIFT_RA {
                    break
                }
                let c = aux_int_to_int32(l.aux_int)
                let y = l.args[1]
                let x = l.args[0]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMCM_PSHIFT_RA, types::type_flags)
                v0.aux_int = int32_to_aux_int(c)
                v0.add_arg2(x, y)
                b.reset_with_control(BLOCK_ARMG_ENOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMSU_BSHIFT_L_LREG {
                    break
                }
                let z = l.args[2]
                let x = l.args[0]
                let y = l.args[1]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMCM_PSHIFT_L_LREG, types::type_flags)
                v0.add_arg3(x, y, z)
                b.reset_with_control(BLOCK_ARMG_ENOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMSU_BSHIFT_R_LREG {
                    break
                }
                let z = l.args[2]
                let x = l.args[0]
                let y = l.args[1]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMCM_PSHIFT_R_LREG, types::type_flags)
                v0.add_arg3(x, y, z)
                b.reset_with_control(BLOCK_ARMG_ENOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMSU_BSHIFT_R_AREG {
                    break
                }
                let z = l.args[2]
                let x = l.args[0]
                let y = l.args[1]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMCM_PSHIFT_R_AREG, types::type_flags)
                v0.add_arg3(x, y, z)
                b.reset_with_control(BLOCK_ARMG_ENOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMADD {
                    break
                }
                _ = l.args[1]
                let mutable l_0 = l.args[0]
                let mutable l_1 = l.args[1]
                {
                    let mutable i0 = 0
                    while i0 <= 1 {
                        let x = l_0
                        let y = l_1
                        if not (l.uses == 1) {
                            (i0, l_0, l_1) = (i0 + 1, l_1, l_0)
                            continue
                        }
                        let mutable v0 = b.new_value0(v_0.pos, OP_ARMCMN, types::type_flags)
                        v0.add_arg2(x, y)
                        b.reset_with_control(BLOCK_ARMG_ENOOV, v0)
                        return true
                        (i0, l_0, l_1) = (i0 + 1, l_1, l_0)
                    }
                }
                break
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMMULA {
                    break
                }
                let a = l.args[2]
                let x = l.args[0]
                let y = l.args[1]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMCMN, types::type_flags)
                let mutable v1 = b.new_value0(v_0.pos, OP_ARMMUL, x.type)
                v1.add_arg2(x, y)
                v0.add_arg2(a, v1)
                b.reset_with_control(BLOCK_ARMG_ENOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMAD_DCONST {
                    break
                }
                let c = aux_int_to_int32(l.aux_int)
                let x = l.args[0]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMCM_NCONST, types::type_flags)
                v0.aux_int = int32_to_aux_int(c)
                v0.add_arg(x)
                b.reset_with_control(BLOCK_ARMG_ENOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMAD_DSHIFT_LL {
                    break
                }
                let c = aux_int_to_int32(l.aux_int)
                let y = l.args[1]
                let x = l.args[0]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMCM_NSHIFT_LL, types::type_flags)
                v0.aux_int = int32_to_aux_int(c)
                v0.add_arg2(x, y)
                b.reset_with_control(BLOCK_ARMG_ENOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMAD_DSHIFT_RL {
                    break
                }
                let c = aux_int_to_int32(l.aux_int)
                let y = l.args[1]
                let x = l.args[0]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMCM_NSHIFT_RL, types::type_flags)
                v0.aux_int = int32_to_aux_int(c)
                v0.add_arg2(x, y)
                b.reset_with_control(BLOCK_ARMG_ENOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMAD_DSHIFT_RA {
                    break
                }
                let c = aux_int_to_int32(l.aux_int)
                let y = l.args[1]
                let x = l.args[0]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMCM_NSHIFT_RA, types::type_flags)
                v0.aux_int = int32_to_aux_int(c)
                v0.add_arg2(x, y)
                b.reset_with_control(BLOCK_ARMG_ENOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMAD_DSHIFT_L_LREG {
                    break
                }
                let z = l.args[2]
                let x = l.args[0]
                let y = l.args[1]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMCM_NSHIFT_L_LREG, types::type_flags)
                v0.add_arg3(x, y, z)
                b.reset_with_control(BLOCK_ARMG_ENOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMAD_DSHIFT_R_LREG {
                    break
                }
                let z = l.args[2]
                let x = l.args[0]
                let y = l.args[1]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMCM_NSHIFT_R_LREG, types::type_flags)
                v0.add_arg3(x, y, z)
                b.reset_with_control(BLOCK_ARMG_ENOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMAD_DSHIFT_R_AREG {
                    break
                }
                let z = l.args[2]
                let x = l.args[0]
                let y = l.args[1]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMCM_NSHIFT_R_AREG, types::type_flags)
                v0.add_arg3(x, y, z)
                b.reset_with_control(BLOCK_ARMG_ENOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMAND {
                    break
                }
                _ = l.args[1]
                let mutable l_0 = l.args[0]
                let mutable l_1 = l.args[1]
                {
                    let mutable i0 = 0
                    while i0 <= 1 {
                        let x = l_0
                        let y = l_1
                        if not (l.uses == 1) {
                            (i0, l_0, l_1) = (i0 + 1, l_1, l_0)
                            continue
                        }
                        let mutable v0 = b.new_value0(v_0.pos, OP_ARMTST, types::type_flags)
                        v0.add_arg2(x, y)
                        b.reset_with_control(BLOCK_ARMG_ENOOV, v0)
                        return true
                        (i0, l_0, l_1) = (i0 + 1, l_1, l_0)
                    }
                }
                break
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMAN_DCONST {
                    break
                }
                let c = aux_int_to_int32(l.aux_int)
                let x = l.args[0]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMTS_TCONST, types::type_flags)
                v0.aux_int = int32_to_aux_int(c)
                v0.add_arg(x)
                b.reset_with_control(BLOCK_ARMG_ENOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMAN_DSHIFT_LL {
                    break
                }
                let c = aux_int_to_int32(l.aux_int)
                let y = l.args[1]
                let x = l.args[0]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMTS_TSHIFT_LL, types::type_flags)
                v0.aux_int = int32_to_aux_int(c)
                v0.add_arg2(x, y)
                b.reset_with_control(BLOCK_ARMG_ENOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMAN_DSHIFT_RL {
                    break
                }
                let c = aux_int_to_int32(l.aux_int)
                let y = l.args[1]
                let x = l.args[0]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMTS_TSHIFT_RL, types::type_flags)
                v0.aux_int = int32_to_aux_int(c)
                v0.add_arg2(x, y)
                b.reset_with_control(BLOCK_ARMG_ENOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMAN_DSHIFT_RA {
                    break
                }
                let c = aux_int_to_int32(l.aux_int)
                let y = l.args[1]
                let x = l.args[0]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMTS_TSHIFT_RA, types::type_flags)
                v0.aux_int = int32_to_aux_int(c)
                v0.add_arg2(x, y)
                b.reset_with_control(BLOCK_ARMG_ENOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMAN_DSHIFT_L_LREG {
                    break
                }
                let z = l.args[2]
                let x = l.args[0]
                let y = l.args[1]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMTS_TSHIFT_L_LREG, types::type_flags)
                v0.add_arg3(x, y, z)
                b.reset_with_control(BLOCK_ARMG_ENOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMAN_DSHIFT_R_LREG {
                    break
                }
                let z = l.args[2]
                let x = l.args[0]
                let y = l.args[1]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMTS_TSHIFT_R_LREG, types::type_flags)
                v0.add_arg3(x, y, z)
                b.reset_with_control(BLOCK_ARMG_ENOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMAN_DSHIFT_R_AREG {
                    break
                }
                let z = l.args[2]
                let x = l.args[0]
                let y = l.args[1]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMTS_TSHIFT_R_AREG, types::type_flags)
                v0.add_arg3(x, y, z)
                b.reset_with_control(BLOCK_ARMG_ENOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMXOR {
                    break
                }
                _ = l.args[1]
                let mutable l_0 = l.args[0]
                let mutable l_1 = l.args[1]
                {
                    let mutable i0 = 0
                    while i0 <= 1 {
                        let x = l_0
                        let y = l_1
                        if not (l.uses == 1) {
                            (i0, l_0, l_1) = (i0 + 1, l_1, l_0)
                            continue
                        }
                        let mutable v0 = b.new_value0(v_0.pos, OP_ARMTEQ, types::type_flags)
                        v0.add_arg2(x, y)
                        b.reset_with_control(BLOCK_ARMG_ENOOV, v0)
                        return true
                        (i0, l_0, l_1) = (i0 + 1, l_1, l_0)
                    }
                }
                break
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMXO_RCONST {
                    break
                }
                let c = aux_int_to_int32(l.aux_int)
                let x = l.args[0]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMTE_QCONST, types::type_flags)
                v0.aux_int = int32_to_aux_int(c)
                v0.add_arg(x)
                b.reset_with_control(BLOCK_ARMG_ENOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMXO_RSHIFT_LL {
                    break
                }
                let c = aux_int_to_int32(l.aux_int)
                let y = l.args[1]
                let x = l.args[0]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMTE_QSHIFT_LL, types::type_flags)
                v0.aux_int = int32_to_aux_int(c)
                v0.add_arg2(x, y)
                b.reset_with_control(BLOCK_ARMG_ENOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMXO_RSHIFT_RL {
                    break
                }
                let c = aux_int_to_int32(l.aux_int)
                let y = l.args[1]
                let x = l.args[0]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMTE_QSHIFT_RL, types::type_flags)
                v0.aux_int = int32_to_aux_int(c)
                v0.add_arg2(x, y)
                b.reset_with_control(BLOCK_ARMG_ENOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMXO_RSHIFT_RA {
                    break
                }
                let c = aux_int_to_int32(l.aux_int)
                let y = l.args[1]
                let x = l.args[0]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMTE_QSHIFT_RA, types::type_flags)
                v0.aux_int = int32_to_aux_int(c)
                v0.add_arg2(x, y)
                b.reset_with_control(BLOCK_ARMG_ENOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMXO_RSHIFT_L_LREG {
                    break
                }
                let z = l.args[2]
                let x = l.args[0]
                let y = l.args[1]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMTE_QSHIFT_L_LREG, types::type_flags)
                v0.add_arg3(x, y, z)
                b.reset_with_control(BLOCK_ARMG_ENOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMXO_RSHIFT_R_LREG {
                    break
                }
                let z = l.args[2]
                let x = l.args[0]
                let y = l.args[1]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMTE_QSHIFT_R_LREG, types::type_flags)
                v0.add_arg3(x, y, z)
                b.reset_with_control(BLOCK_ARMG_ENOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMXO_RSHIFT_R_AREG {
                    break
                }
                let z = l.args[2]
                let x = l.args[0]
                let y = l.args[1]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMTE_QSHIFT_R_AREG, types::type_flags)
                v0.add_arg3(x, y, z)
                b.reset_with_control(BLOCK_ARMG_ENOOV, v0)
                return true
            }
        }
        BLOCK_ARMG_ENOOV => {
            while b.controls[0].op == OP_ARM_FLAG_CONSTANT {
                let v_0 = b.controls[0]
                let fc = aux_int_to_flag_constant(v_0.aux_int)
                if not fc.ge_noov() {
                    break
                }
                b.reset(BLOCK_FIRST)
                return true
            }
            while b.controls[0].op == OP_ARM_FLAG_CONSTANT {
                let v_0 = b.controls[0]
                let fc = aux_int_to_flag_constant(v_0.aux_int)
                if not (not fc.ge_noov()) {
                    break
                }
                b.reset(BLOCK_FIRST)
                b.swap_successors()
                return true
            }
            while b.controls[0].op == OP_ARM_INVERT_FLAGS {
                let v_0 = b.controls[0]
                let cmp = v_0.args[0]
                b.reset_with_control(BLOCK_ARML_ENOOV, cmp)
                return true
            }
        }
        BLOCK_ARMGT => {
            while b.controls[0].op == OP_ARM_FLAG_CONSTANT {
                let v_0 = b.controls[0]
                let fc = aux_int_to_flag_constant(v_0.aux_int)
                if not fc.gt() {
                    break
                }
                b.reset(BLOCK_FIRST)
                return true
            }
            while b.controls[0].op == OP_ARM_FLAG_CONSTANT {
                let v_0 = b.controls[0]
                let fc = aux_int_to_flag_constant(v_0.aux_int)
                if not (not fc.gt()) {
                    break
                }
                b.reset(BLOCK_FIRST)
                b.swap_successors()
                return true
            }
            while b.controls[0].op == OP_ARM_INVERT_FLAGS {
                let v_0 = b.controls[0]
                let cmp = v_0.args[0]
                b.reset_with_control(BLOCK_ARMLT, cmp)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMSUB {
                    break
                }
                let y = l.args[1]
                let x = l.args[0]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMCMP, types::type_flags)
                v0.add_arg2(x, y)
                b.reset_with_control(BLOCK_ARMG_TNOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMMULS {
                    break
                }
                let a = l.args[2]
                let x = l.args[0]
                let y = l.args[1]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMCMP, types::type_flags)
                let mutable v1 = b.new_value0(v_0.pos, OP_ARMMUL, x.type)
                v1.add_arg2(x, y)
                v0.add_arg2(a, v1)
                b.reset_with_control(BLOCK_ARMG_TNOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMSU_BCONST {
                    break
                }
                let c = aux_int_to_int32(l.aux_int)
                let x = l.args[0]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMCM_PCONST, types::type_flags)
                v0.aux_int = int32_to_aux_int(c)
                v0.add_arg(x)
                b.reset_with_control(BLOCK_ARMG_TNOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMSU_BSHIFT_LL {
                    break
                }
                let c = aux_int_to_int32(l.aux_int)
                let y = l.args[1]
                let x = l.args[0]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMCM_PSHIFT_LL, types::type_flags)
                v0.aux_int = int32_to_aux_int(c)
                v0.add_arg2(x, y)
                b.reset_with_control(BLOCK_ARMG_TNOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMSU_BSHIFT_RL {
                    break
                }
                let c = aux_int_to_int32(l.aux_int)
                let y = l.args[1]
                let x = l.args[0]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMCM_PSHIFT_RL, types::type_flags)
                v0.aux_int = int32_to_aux_int(c)
                v0.add_arg2(x, y)
                b.reset_with_control(BLOCK_ARMG_TNOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMSU_BSHIFT_RA {
                    break
                }
                let c = aux_int_to_int32(l.aux_int)
                let y = l.args[1]
                let x = l.args[0]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMCM_PSHIFT_RA, types::type_flags)
                v0.aux_int = int32_to_aux_int(c)
                v0.add_arg2(x, y)
                b.reset_with_control(BLOCK_ARMG_TNOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMSU_BSHIFT_L_LREG {
                    break
                }
                let z = l.args[2]
                let x = l.args[0]
                let y = l.args[1]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMCM_PSHIFT_L_LREG, types::type_flags)
                v0.add_arg3(x, y, z)
                b.reset_with_control(BLOCK_ARMG_TNOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMSU_BSHIFT_R_LREG {
                    break
                }
                let z = l.args[2]
                let x = l.args[0]
                let y = l.args[1]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMCM_PSHIFT_R_LREG, types::type_flags)
                v0.add_arg3(x, y, z)
                b.reset_with_control(BLOCK_ARMG_TNOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMSU_BSHIFT_R_AREG {
                    break
                }
                let z = l.args[2]
                let x = l.args[0]
                let y = l.args[1]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMCM_PSHIFT_R_AREG, types::type_flags)
                v0.add_arg3(x, y, z)
                b.reset_with_control(BLOCK_ARMG_TNOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMADD {
                    break
                }
                _ = l.args[1]
                let mutable l_0 = l.args[0]
                let mutable l_1 = l.args[1]
                {
                    let mutable i0 = 0
                    while i0 <= 1 {
                        let x = l_0
                        let y = l_1
                        if not (l.uses == 1) {
                            (i0, l_0, l_1) = (i0 + 1, l_1, l_0)
                            continue
                        }
                        let mutable v0 = b.new_value0(v_0.pos, OP_ARMCMN, types::type_flags)
                        v0.add_arg2(x, y)
                        b.reset_with_control(BLOCK_ARMG_TNOOV, v0)
                        return true
                        (i0, l_0, l_1) = (i0 + 1, l_1, l_0)
                    }
                }
                break
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMAD_DCONST {
                    break
                }
                let c = aux_int_to_int32(l.aux_int)
                let x = l.args[0]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMCM_NCONST, types::type_flags)
                v0.aux_int = int32_to_aux_int(c)
                v0.add_arg(x)
                b.reset_with_control(BLOCK_ARMG_TNOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMAD_DSHIFT_LL {
                    break
                }
                let c = aux_int_to_int32(l.aux_int)
                let y = l.args[1]
                let x = l.args[0]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMCM_NSHIFT_LL, types::type_flags)
                v0.aux_int = int32_to_aux_int(c)
                v0.add_arg2(x, y)
                b.reset_with_control(BLOCK_ARMG_TNOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMAD_DSHIFT_RL {
                    break
                }
                let c = aux_int_to_int32(l.aux_int)
                let y = l.args[1]
                let x = l.args[0]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMCM_NSHIFT_RL, types::type_flags)
                v0.aux_int = int32_to_aux_int(c)
                v0.add_arg2(x, y)
                b.reset_with_control(BLOCK_ARMG_TNOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMAD_DSHIFT_RA {
                    break
                }
                let c = aux_int_to_int32(l.aux_int)
                let y = l.args[1]
                let x = l.args[0]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMCM_NSHIFT_RA, types::type_flags)
                v0.aux_int = int32_to_aux_int(c)
                v0.add_arg2(x, y)
                b.reset_with_control(BLOCK_ARMG_TNOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMAD_DSHIFT_L_LREG {
                    break
                }
                let z = l.args[2]
                let x = l.args[0]
                let y = l.args[1]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMCM_NSHIFT_L_LREG, types::type_flags)
                v0.add_arg3(x, y, z)
                b.reset_with_control(BLOCK_ARMG_TNOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMAD_DSHIFT_R_LREG {
                    break
                }
                let z = l.args[2]
                let x = l.args[0]
                let y = l.args[1]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMCM_NSHIFT_R_LREG, types::type_flags)
                v0.add_arg3(x, y, z)
                b.reset_with_control(BLOCK_ARMG_TNOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMAD_DSHIFT_R_AREG {
                    break
                }
                let z = l.args[2]
                let x = l.args[0]
                let y = l.args[1]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMCM_NSHIFT_R_AREG, types::type_flags)
                v0.add_arg3(x, y, z)
                b.reset_with_control(BLOCK_ARMG_TNOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMMULA {
                    break
                }
                let a = l.args[2]
                let x = l.args[0]
                let y = l.args[1]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMCMN, types::type_flags)
                let mutable v1 = b.new_value0(v_0.pos, OP_ARMMUL, x.type)
                v1.add_arg2(x, y)
                v0.add_arg2(a, v1)
                b.reset_with_control(BLOCK_ARMG_TNOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMAND {
                    break
                }
                _ = l.args[1]
                let mutable l_0 = l.args[0]
                let mutable l_1 = l.args[1]
                {
                    let mutable i0 = 0
                    while i0 <= 1 {
                        let x = l_0
                        let y = l_1
                        if not (l.uses == 1) {
                            (i0, l_0, l_1) = (i0 + 1, l_1, l_0)
                            continue
                        }
                        let mutable v0 = b.new_value0(v_0.pos, OP_ARMTST, types::type_flags)
                        v0.add_arg2(x, y)
                        b.reset_with_control(BLOCK_ARMG_TNOOV, v0)
                        return true
                        (i0, l_0, l_1) = (i0 + 1, l_1, l_0)
                    }
                }
                break
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMAN_DCONST {
                    break
                }
                let c = aux_int_to_int32(l.aux_int)
                let x = l.args[0]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMTS_TCONST, types::type_flags)
                v0.aux_int = int32_to_aux_int(c)
                v0.add_arg(x)
                b.reset_with_control(BLOCK_ARMG_TNOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMAN_DSHIFT_LL {
                    break
                }
                let c = aux_int_to_int32(l.aux_int)
                let y = l.args[1]
                let x = l.args[0]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMTS_TSHIFT_LL, types::type_flags)
                v0.aux_int = int32_to_aux_int(c)
                v0.add_arg2(x, y)
                b.reset_with_control(BLOCK_ARMG_TNOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMAN_DSHIFT_RL {
                    break
                }
                let c = aux_int_to_int32(l.aux_int)
                let y = l.args[1]
                let x = l.args[0]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMTS_TSHIFT_RL, types::type_flags)
                v0.aux_int = int32_to_aux_int(c)
                v0.add_arg2(x, y)
                b.reset_with_control(BLOCK_ARMG_TNOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMAN_DSHIFT_RA {
                    break
                }
                let c = aux_int_to_int32(l.aux_int)
                let y = l.args[1]
                let x = l.args[0]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMTS_TSHIFT_RA, types::type_flags)
                v0.aux_int = int32_to_aux_int(c)
                v0.add_arg2(x, y)
                b.reset_with_control(BLOCK_ARMG_TNOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMAN_DSHIFT_L_LREG {
                    break
                }
                let z = l.args[2]
                let x = l.args[0]
                let y = l.args[1]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMTS_TSHIFT_L_LREG, types::type_flags)
                v0.add_arg3(x, y, z)
                b.reset_with_control(BLOCK_ARMG_TNOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMAN_DSHIFT_R_LREG {
                    break
                }
                let z = l.args[2]
                let x = l.args[0]
                let y = l.args[1]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMTS_TSHIFT_R_LREG, types::type_flags)
                v0.add_arg3(x, y, z)
                b.reset_with_control(BLOCK_ARMG_TNOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMAN_DSHIFT_R_AREG {
                    break
                }
                let z = l.args[2]
                let x = l.args[0]
                let y = l.args[1]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMTS_TSHIFT_R_AREG, types::type_flags)
                v0.add_arg3(x, y, z)
                b.reset_with_control(BLOCK_ARMG_TNOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMXOR {
                    break
                }
                _ = l.args[1]
                let mutable l_0 = l.args[0]
                let mutable l_1 = l.args[1]
                {
                    let mutable i0 = 0
                    while i0 <= 1 {
                        let x = l_0
                        let y = l_1
                        if not (l.uses == 1) {
                            (i0, l_0, l_1) = (i0 + 1, l_1, l_0)
                            continue
                        }
                        let mutable v0 = b.new_value0(v_0.pos, OP_ARMTEQ, types::type_flags)
                        v0.add_arg2(x, y)
                        b.reset_with_control(BLOCK_ARMG_TNOOV, v0)
                        return true
                        (i0, l_0, l_1) = (i0 + 1, l_1, l_0)
                    }
                }
                break
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMXO_RCONST {
                    break
                }
                let c = aux_int_to_int32(l.aux_int)
                let x = l.args[0]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMTE_QCONST, types::type_flags)
                v0.aux_int = int32_to_aux_int(c)
                v0.add_arg(x)
                b.reset_with_control(BLOCK_ARMG_TNOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMXO_RSHIFT_LL {
                    break
                }
                let c = aux_int_to_int32(l.aux_int)
                let y = l.args[1]
                let x = l.args[0]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMTE_QSHIFT_LL, types::type_flags)
                v0.aux_int = int32_to_aux_int(c)
                v0.add_arg2(x, y)
                b.reset_with_control(BLOCK_ARMG_TNOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMXO_RSHIFT_RL {
                    break
                }
                let c = aux_int_to_int32(l.aux_int)
                let y = l.args[1]
                let x = l.args[0]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMTE_QSHIFT_RL, types::type_flags)
                v0.aux_int = int32_to_aux_int(c)
                v0.add_arg2(x, y)
                b.reset_with_control(BLOCK_ARMG_TNOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMXO_RSHIFT_RA {
                    break
                }
                let c = aux_int_to_int32(l.aux_int)
                let y = l.args[1]
                let x = l.args[0]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMTE_QSHIFT_RA, types::type_flags)
                v0.aux_int = int32_to_aux_int(c)
                v0.add_arg2(x, y)
                b.reset_with_control(BLOCK_ARMG_TNOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMXO_RSHIFT_L_LREG {
                    break
                }
                let z = l.args[2]
                let x = l.args[0]
                let y = l.args[1]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMTE_QSHIFT_L_LREG, types::type_flags)
                v0.add_arg3(x, y, z)
                b.reset_with_control(BLOCK_ARMG_TNOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMXO_RSHIFT_R_LREG {
                    break
                }
                let z = l.args[2]
                let x = l.args[0]
                let y = l.args[1]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMTE_QSHIFT_R_LREG, types::type_flags)
                v0.add_arg3(x, y, z)
                b.reset_with_control(BLOCK_ARMG_TNOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMXO_RSHIFT_R_AREG {
                    break
                }
                let z = l.args[2]
                let x = l.args[0]
                let y = l.args[1]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMTE_QSHIFT_R_AREG, types::type_flags)
                v0.add_arg3(x, y, z)
                b.reset_with_control(BLOCK_ARMG_TNOOV, v0)
                return true
            }
        }
        BLOCK_ARMG_TNOOV => {
            while b.controls[0].op == OP_ARM_FLAG_CONSTANT {
                let v_0 = b.controls[0]
                let fc = aux_int_to_flag_constant(v_0.aux_int)
                if not fc.gt_noov() {
                    break
                }
                b.reset(BLOCK_FIRST)
                return true
            }
            while b.controls[0].op == OP_ARM_FLAG_CONSTANT {
                let v_0 = b.controls[0]
                let fc = aux_int_to_flag_constant(v_0.aux_int)
                if not (not fc.gt_noov()) {
                    break
                }
                b.reset(BLOCK_FIRST)
                b.swap_successors()
                return true
            }
            while b.controls[0].op == OP_ARM_INVERT_FLAGS {
                let v_0 = b.controls[0]
                let cmp = v_0.args[0]
                b.reset_with_control(BLOCK_ARML_TNOOV, cmp)
                return true
            }
        }
        BLOCK_IF => {
            while b.controls[0].op == OP_ARM_EQUAL {
                let v_0 = b.controls[0]
                let cc = v_0.args[0]
                b.reset_with_control(BLOCK_ARMEQ, cc)
                return true
            }
            while b.controls[0].op == OP_ARM_NOT_EQUAL {
                let v_0 = b.controls[0]
                let cc = v_0.args[0]
                b.reset_with_control(BLOCK_ARMNE, cc)
                return true
            }
            while b.controls[0].op == OP_ARM_LESS_THAN {
                let v_0 = b.controls[0]
                let cc = v_0.args[0]
                b.reset_with_control(BLOCK_ARMLT, cc)
                return true
            }
            while b.controls[0].op == OP_ARM_LESS_THAN_U {
                let v_0 = b.controls[0]
                let cc = v_0.args[0]
                b.reset_with_control(BLOCK_ARMULT, cc)
                return true
            }
            while b.controls[0].op == OP_ARM_LESS_EQUAL {
                let v_0 = b.controls[0]
                let cc = v_0.args[0]
                b.reset_with_control(BLOCK_ARMLE, cc)
                return true
            }
            while b.controls[0].op == OP_ARM_LESS_EQUAL_U {
                let v_0 = b.controls[0]
                let cc = v_0.args[0]
                b.reset_with_control(BLOCK_ARMULE, cc)
                return true
            }
            while b.controls[0].op == OP_ARM_GREATER_THAN {
                let v_0 = b.controls[0]
                let cc = v_0.args[0]
                b.reset_with_control(BLOCK_ARMGT, cc)
                return true
            }
            while b.controls[0].op == OP_ARM_GREATER_THAN_U {
                let v_0 = b.controls[0]
                let cc = v_0.args[0]
                b.reset_with_control(BLOCK_ARMUGT, cc)
                return true
            }
            while b.controls[0].op == OP_ARM_GREATER_EQUAL {
                let v_0 = b.controls[0]
                let cc = v_0.args[0]
                b.reset_with_control(BLOCK_ARMGE, cc)
                return true
            }
            while b.controls[0].op == OP_ARM_GREATER_EQUAL_U {
                let v_0 = b.controls[0]
                let cc = v_0.args[0]
                b.reset_with_control(BLOCK_ARMUGE, cc)
                return true
            }
            loop {
                let cond = b.controls[0]
                let mutable v0 = b.new_value0(cond.pos, OP_ARMCM_PCONST, types::type_flags)
                v0.aux_int = int32_to_aux_int(0)
                v0.add_arg(cond)
                b.reset_with_control(BLOCK_ARMNE, v0)
                return true
            }
        }
        BLOCK_ARMLE => {
            while b.controls[0].op == OP_ARM_FLAG_CONSTANT {
                let v_0 = b.controls[0]
                let fc = aux_int_to_flag_constant(v_0.aux_int)
                if not fc.le() {
                    break
                }
                b.reset(BLOCK_FIRST)
                return true
            }
            while b.controls[0].op == OP_ARM_FLAG_CONSTANT {
                let v_0 = b.controls[0]
                let fc = aux_int_to_flag_constant(v_0.aux_int)
                if not (not fc.le()) {
                    break
                }
                b.reset(BLOCK_FIRST)
                b.swap_successors()
                return true
            }
            while b.controls[0].op == OP_ARM_INVERT_FLAGS {
                let v_0 = b.controls[0]
                let cmp = v_0.args[0]
                b.reset_with_control(BLOCK_ARMGE, cmp)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMSUB {
                    break
                }
                let y = l.args[1]
                let x = l.args[0]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMCMP, types::type_flags)
                v0.add_arg2(x, y)
                b.reset_with_control(BLOCK_ARML_ENOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMMULS {
                    break
                }
                let a = l.args[2]
                let x = l.args[0]
                let y = l.args[1]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMCMP, types::type_flags)
                let mutable v1 = b.new_value0(v_0.pos, OP_ARMMUL, x.type)
                v1.add_arg2(x, y)
                v0.add_arg2(a, v1)
                b.reset_with_control(BLOCK_ARML_ENOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMSU_BCONST {
                    break
                }
                let c = aux_int_to_int32(l.aux_int)
                let x = l.args[0]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMCM_PCONST, types::type_flags)
                v0.aux_int = int32_to_aux_int(c)
                v0.add_arg(x)
                b.reset_with_control(BLOCK_ARML_ENOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMSU_BSHIFT_LL {
                    break
                }
                let c = aux_int_to_int32(l.aux_int)
                let y = l.args[1]
                let x = l.args[0]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMCM_PSHIFT_LL, types::type_flags)
                v0.aux_int = int32_to_aux_int(c)
                v0.add_arg2(x, y)
                b.reset_with_control(BLOCK_ARML_ENOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMSU_BSHIFT_RL {
                    break
                }
                let c = aux_int_to_int32(l.aux_int)
                let y = l.args[1]
                let x = l.args[0]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMCM_PSHIFT_RL, types::type_flags)
                v0.aux_int = int32_to_aux_int(c)
                v0.add_arg2(x, y)
                b.reset_with_control(BLOCK_ARML_ENOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMSU_BSHIFT_RA {
                    break
                }
                let c = aux_int_to_int32(l.aux_int)
                let y = l.args[1]
                let x = l.args[0]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMCM_PSHIFT_RA, types::type_flags)
                v0.aux_int = int32_to_aux_int(c)
                v0.add_arg2(x, y)
                b.reset_with_control(BLOCK_ARML_ENOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMSU_BSHIFT_L_LREG {
                    break
                }
                let z = l.args[2]
                let x = l.args[0]
                let y = l.args[1]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMCM_PSHIFT_L_LREG, types::type_flags)
                v0.add_arg3(x, y, z)
                b.reset_with_control(BLOCK_ARML_ENOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMSU_BSHIFT_R_LREG {
                    break
                }
                let z = l.args[2]
                let x = l.args[0]
                let y = l.args[1]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMCM_PSHIFT_R_LREG, types::type_flags)
                v0.add_arg3(x, y, z)
                b.reset_with_control(BLOCK_ARML_ENOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMSU_BSHIFT_R_AREG {
                    break
                }
                let z = l.args[2]
                let x = l.args[0]
                let y = l.args[1]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMCM_PSHIFT_R_AREG, types::type_flags)
                v0.add_arg3(x, y, z)
                b.reset_with_control(BLOCK_ARML_ENOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMADD {
                    break
                }
                _ = l.args[1]
                let mutable l_0 = l.args[0]
                let mutable l_1 = l.args[1]
                {
                    let mutable i0 = 0
                    while i0 <= 1 {
                        let x = l_0
                        let y = l_1
                        if not (l.uses == 1) {
                            (i0, l_0, l_1) = (i0 + 1, l_1, l_0)
                            continue
                        }
                        let mutable v0 = b.new_value0(v_0.pos, OP_ARMCMN, types::type_flags)
                        v0.add_arg2(x, y)
                        b.reset_with_control(BLOCK_ARML_ENOOV, v0)
                        return true
                        (i0, l_0, l_1) = (i0 + 1, l_1, l_0)
                    }
                }
                break
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMMULA {
                    break
                }
                let a = l.args[2]
                let x = l.args[0]
                let y = l.args[1]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMCMN, types::type_flags)
                let mutable v1 = b.new_value0(v_0.pos, OP_ARMMUL, x.type)
                v1.add_arg2(x, y)
                v0.add_arg2(a, v1)
                b.reset_with_control(BLOCK_ARML_ENOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMAD_DCONST {
                    break
                }
                let c = aux_int_to_int32(l.aux_int)
                let x = l.args[0]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMCM_NCONST, types::type_flags)
                v0.aux_int = int32_to_aux_int(c)
                v0.add_arg(x)
                b.reset_with_control(BLOCK_ARML_ENOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMAD_DSHIFT_LL {
                    break
                }
                let c = aux_int_to_int32(l.aux_int)
                let y = l.args[1]
                let x = l.args[0]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMCM_NSHIFT_LL, types::type_flags)
                v0.aux_int = int32_to_aux_int(c)
                v0.add_arg2(x, y)
                b.reset_with_control(BLOCK_ARML_ENOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMAD_DSHIFT_RL {
                    break
                }
                let c = aux_int_to_int32(l.aux_int)
                let y = l.args[1]
                let x = l.args[0]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMCM_NSHIFT_RL, types::type_flags)
                v0.aux_int = int32_to_aux_int(c)
                v0.add_arg2(x, y)
                b.reset_with_control(BLOCK_ARML_ENOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMAD_DSHIFT_RA {
                    break
                }
                let c = aux_int_to_int32(l.aux_int)
                let y = l.args[1]
                let x = l.args[0]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMCM_NSHIFT_RA, types::type_flags)
                v0.aux_int = int32_to_aux_int(c)
                v0.add_arg2(x, y)
                b.reset_with_control(BLOCK_ARML_ENOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMAD_DSHIFT_L_LREG {
                    break
                }
                let z = l.args[2]
                let x = l.args[0]
                let y = l.args[1]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMCM_NSHIFT_L_LREG, types::type_flags)
                v0.add_arg3(x, y, z)
                b.reset_with_control(BLOCK_ARML_ENOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMAD_DSHIFT_R_LREG {
                    break
                }
                let z = l.args[2]
                let x = l.args[0]
                let y = l.args[1]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMCM_NSHIFT_R_LREG, types::type_flags)
                v0.add_arg3(x, y, z)
                b.reset_with_control(BLOCK_ARML_ENOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMAD_DSHIFT_R_AREG {
                    break
                }
                let z = l.args[2]
                let x = l.args[0]
                let y = l.args[1]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMCM_NSHIFT_R_AREG, types::type_flags)
                v0.add_arg3(x, y, z)
                b.reset_with_control(BLOCK_ARML_ENOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMAND {
                    break
                }
                _ = l.args[1]
                let mutable l_0 = l.args[0]
                let mutable l_1 = l.args[1]
                {
                    let mutable i0 = 0
                    while i0 <= 1 {
                        let x = l_0
                        let y = l_1
                        if not (l.uses == 1) {
                            (i0, l_0, l_1) = (i0 + 1, l_1, l_0)
                            continue
                        }
                        let mutable v0 = b.new_value0(v_0.pos, OP_ARMTST, types::type_flags)
                        v0.add_arg2(x, y)
                        b.reset_with_control(BLOCK_ARML_ENOOV, v0)
                        return true
                        (i0, l_0, l_1) = (i0 + 1, l_1, l_0)
                    }
                }
                break
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMAN_DCONST {
                    break
                }
                let c = aux_int_to_int32(l.aux_int)
                let x = l.args[0]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMTS_TCONST, types::type_flags)
                v0.aux_int = int32_to_aux_int(c)
                v0.add_arg(x)
                b.reset_with_control(BLOCK_ARML_ENOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMAN_DSHIFT_LL {
                    break
                }
                let c = aux_int_to_int32(l.aux_int)
                let y = l.args[1]
                let x = l.args[0]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMTS_TSHIFT_LL, types::type_flags)
                v0.aux_int = int32_to_aux_int(c)
                v0.add_arg2(x, y)
                b.reset_with_control(BLOCK_ARML_ENOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMAN_DSHIFT_RL {
                    break
                }
                let c = aux_int_to_int32(l.aux_int)
                let y = l.args[1]
                let x = l.args[0]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMTS_TSHIFT_RL, types::type_flags)
                v0.aux_int = int32_to_aux_int(c)
                v0.add_arg2(x, y)
                b.reset_with_control(BLOCK_ARML_ENOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMAN_DSHIFT_RA {
                    break
                }
                let c = aux_int_to_int32(l.aux_int)
                let y = l.args[1]
                let x = l.args[0]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMTS_TSHIFT_RA, types::type_flags)
                v0.aux_int = int32_to_aux_int(c)
                v0.add_arg2(x, y)
                b.reset_with_control(BLOCK_ARML_ENOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMAN_DSHIFT_L_LREG {
                    break
                }
                let z = l.args[2]
                let x = l.args[0]
                let y = l.args[1]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMTS_TSHIFT_L_LREG, types::type_flags)
                v0.add_arg3(x, y, z)
                b.reset_with_control(BLOCK_ARML_ENOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMAN_DSHIFT_R_LREG {
                    break
                }
                let z = l.args[2]
                let x = l.args[0]
                let y = l.args[1]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMTS_TSHIFT_R_LREG, types::type_flags)
                v0.add_arg3(x, y, z)
                b.reset_with_control(BLOCK_ARML_ENOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMAN_DSHIFT_R_AREG {
                    break
                }
                let z = l.args[2]
                let x = l.args[0]
                let y = l.args[1]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMTS_TSHIFT_R_AREG, types::type_flags)
                v0.add_arg3(x, y, z)
                b.reset_with_control(BLOCK_ARML_ENOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMXOR {
                    break
                }
                _ = l.args[1]
                let mutable l_0 = l.args[0]
                let mutable l_1 = l.args[1]
                {
                    let mutable i0 = 0
                    while i0 <= 1 {
                        let x = l_0
                        let y = l_1
                        if not (l.uses == 1) {
                            (i0, l_0, l_1) = (i0 + 1, l_1, l_0)
                            continue
                        }
                        let mutable v0 = b.new_value0(v_0.pos, OP_ARMTEQ, types::type_flags)
                        v0.add_arg2(x, y)
                        b.reset_with_control(BLOCK_ARML_ENOOV, v0)
                        return true
                        (i0, l_0, l_1) = (i0 + 1, l_1, l_0)
                    }
                }
                break
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMXO_RCONST {
                    break
                }
                let c = aux_int_to_int32(l.aux_int)
                let x = l.args[0]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMTE_QCONST, types::type_flags)
                v0.aux_int = int32_to_aux_int(c)
                v0.add_arg(x)
                b.reset_with_control(BLOCK_ARML_ENOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMXO_RSHIFT_LL {
                    break
                }
                let c = aux_int_to_int32(l.aux_int)
                let y = l.args[1]
                let x = l.args[0]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMTE_QSHIFT_LL, types::type_flags)
                v0.aux_int = int32_to_aux_int(c)
                v0.add_arg2(x, y)
                b.reset_with_control(BLOCK_ARML_ENOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMXO_RSHIFT_RL {
                    break
                }
                let c = aux_int_to_int32(l.aux_int)
                let y = l.args[1]
                let x = l.args[0]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMTE_QSHIFT_RL, types::type_flags)
                v0.aux_int = int32_to_aux_int(c)
                v0.add_arg2(x, y)
                b.reset_with_control(BLOCK_ARML_ENOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMXO_RSHIFT_RA {
                    break
                }
                let c = aux_int_to_int32(l.aux_int)
                let y = l.args[1]
                let x = l.args[0]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMTE_QSHIFT_RA, types::type_flags)
                v0.aux_int = int32_to_aux_int(c)
                v0.add_arg2(x, y)
                b.reset_with_control(BLOCK_ARML_ENOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMXO_RSHIFT_L_LREG {
                    break
                }
                let z = l.args[2]
                let x = l.args[0]
                let y = l.args[1]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMTE_QSHIFT_L_LREG, types::type_flags)
                v0.add_arg3(x, y, z)
                b.reset_with_control(BLOCK_ARML_ENOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMXO_RSHIFT_R_LREG {
                    break
                }
                let z = l.args[2]
                let x = l.args[0]
                let y = l.args[1]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMTE_QSHIFT_R_LREG, types::type_flags)
                v0.add_arg3(x, y, z)
                b.reset_with_control(BLOCK_ARML_ENOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMXO_RSHIFT_R_AREG {
                    break
                }
                let z = l.args[2]
                let x = l.args[0]
                let y = l.args[1]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMTE_QSHIFT_R_AREG, types::type_flags)
                v0.add_arg3(x, y, z)
                b.reset_with_control(BLOCK_ARML_ENOOV, v0)
                return true
            }
        }
        BLOCK_ARML_ENOOV => {
            while b.controls[0].op == OP_ARM_FLAG_CONSTANT {
                let v_0 = b.controls[0]
                let fc = aux_int_to_flag_constant(v_0.aux_int)
                if not fc.le_noov() {
                    break
                }
                b.reset(BLOCK_FIRST)
                return true
            }
            while b.controls[0].op == OP_ARM_FLAG_CONSTANT {
                let v_0 = b.controls[0]
                let fc = aux_int_to_flag_constant(v_0.aux_int)
                if not (not fc.le_noov()) {
                    break
                }
                b.reset(BLOCK_FIRST)
                b.swap_successors()
                return true
            }
            while b.controls[0].op == OP_ARM_INVERT_FLAGS {
                let v_0 = b.controls[0]
                let cmp = v_0.args[0]
                b.reset_with_control(BLOCK_ARMG_ENOOV, cmp)
                return true
            }
        }
        BLOCK_ARMLT => {
            while b.controls[0].op == OP_ARM_FLAG_CONSTANT {
                let v_0 = b.controls[0]
                let fc = aux_int_to_flag_constant(v_0.aux_int)
                if not fc.lt() {
                    break
                }
                b.reset(BLOCK_FIRST)
                return true
            }
            while b.controls[0].op == OP_ARM_FLAG_CONSTANT {
                let v_0 = b.controls[0]
                let fc = aux_int_to_flag_constant(v_0.aux_int)
                if not (not fc.lt()) {
                    break
                }
                b.reset(BLOCK_FIRST)
                b.swap_successors()
                return true
            }
            while b.controls[0].op == OP_ARM_INVERT_FLAGS {
                let v_0 = b.controls[0]
                let cmp = v_0.args[0]
                b.reset_with_control(BLOCK_ARMGT, cmp)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMSUB {
                    break
                }
                let y = l.args[1]
                let x = l.args[0]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMCMP, types::type_flags)
                v0.add_arg2(x, y)
                b.reset_with_control(BLOCK_ARML_TNOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMMULS {
                    break
                }
                let a = l.args[2]
                let x = l.args[0]
                let y = l.args[1]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMCMP, types::type_flags)
                let mutable v1 = b.new_value0(v_0.pos, OP_ARMMUL, x.type)
                v1.add_arg2(x, y)
                v0.add_arg2(a, v1)
                b.reset_with_control(BLOCK_ARML_TNOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMSU_BCONST {
                    break
                }
                let c = aux_int_to_int32(l.aux_int)
                let x = l.args[0]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMCM_PCONST, types::type_flags)
                v0.aux_int = int32_to_aux_int(c)
                v0.add_arg(x)
                b.reset_with_control(BLOCK_ARML_TNOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMSU_BSHIFT_LL {
                    break
                }
                let c = aux_int_to_int32(l.aux_int)
                let y = l.args[1]
                let x = l.args[0]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMCM_PSHIFT_LL, types::type_flags)
                v0.aux_int = int32_to_aux_int(c)
                v0.add_arg2(x, y)
                b.reset_with_control(BLOCK_ARML_TNOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMSU_BSHIFT_RL {
                    break
                }
                let c = aux_int_to_int32(l.aux_int)
                let y = l.args[1]
                let x = l.args[0]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMCM_PSHIFT_RL, types::type_flags)
                v0.aux_int = int32_to_aux_int(c)
                v0.add_arg2(x, y)
                b.reset_with_control(BLOCK_ARML_TNOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMSU_BSHIFT_RA {
                    break
                }
                let c = aux_int_to_int32(l.aux_int)
                let y = l.args[1]
                let x = l.args[0]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMCM_PSHIFT_RA, types::type_flags)
                v0.aux_int = int32_to_aux_int(c)
                v0.add_arg2(x, y)
                b.reset_with_control(BLOCK_ARML_TNOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMSU_BSHIFT_L_LREG {
                    break
                }
                let z = l.args[2]
                let x = l.args[0]
                let y = l.args[1]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMCM_PSHIFT_L_LREG, types::type_flags)
                v0.add_arg3(x, y, z)
                b.reset_with_control(BLOCK_ARML_TNOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMSU_BSHIFT_R_LREG {
                    break
                }
                let z = l.args[2]
                let x = l.args[0]
                let y = l.args[1]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMCM_PSHIFT_R_LREG, types::type_flags)
                v0.add_arg3(x, y, z)
                b.reset_with_control(BLOCK_ARML_TNOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMSU_BSHIFT_R_AREG {
                    break
                }
                let z = l.args[2]
                let x = l.args[0]
                let y = l.args[1]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMCM_PSHIFT_R_AREG, types::type_flags)
                v0.add_arg3(x, y, z)
                b.reset_with_control(BLOCK_ARML_TNOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMADD {
                    break
                }
                _ = l.args[1]
                let mutable l_0 = l.args[0]
                let mutable l_1 = l.args[1]
                {
                    let mutable i0 = 0
                    while i0 <= 1 {
                        let x = l_0
                        let y = l_1
                        if not (l.uses == 1) {
                            (i0, l_0, l_1) = (i0 + 1, l_1, l_0)
                            continue
                        }
                        let mutable v0 = b.new_value0(v_0.pos, OP_ARMCMN, types::type_flags)
                        v0.add_arg2(x, y)
                        b.reset_with_control(BLOCK_ARML_TNOOV, v0)
                        return true
                        (i0, l_0, l_1) = (i0 + 1, l_1, l_0)
                    }
                }
                break
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMMULA {
                    break
                }
                let a = l.args[2]
                let x = l.args[0]
                let y = l.args[1]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMCMN, types::type_flags)
                let mutable v1 = b.new_value0(v_0.pos, OP_ARMMUL, x.type)
                v1.add_arg2(x, y)
                v0.add_arg2(a, v1)
                b.reset_with_control(BLOCK_ARML_TNOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMAD_DCONST {
                    break
                }
                let c = aux_int_to_int32(l.aux_int)
                let x = l.args[0]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMCM_NCONST, types::type_flags)
                v0.aux_int = int32_to_aux_int(c)
                v0.add_arg(x)
                b.reset_with_control(BLOCK_ARML_TNOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMAD_DSHIFT_LL {
                    break
                }
                let c = aux_int_to_int32(l.aux_int)
                let y = l.args[1]
                let x = l.args[0]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMCM_NSHIFT_LL, types::type_flags)
                v0.aux_int = int32_to_aux_int(c)
                v0.add_arg2(x, y)
                b.reset_with_control(BLOCK_ARML_TNOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMAD_DSHIFT_RL {
                    break
                }
                let c = aux_int_to_int32(l.aux_int)
                let y = l.args[1]
                let x = l.args[0]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMCM_NSHIFT_RL, types::type_flags)
                v0.aux_int = int32_to_aux_int(c)
                v0.add_arg2(x, y)
                b.reset_with_control(BLOCK_ARML_TNOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMAD_DSHIFT_RA {
                    break
                }
                let c = aux_int_to_int32(l.aux_int)
                let y = l.args[1]
                let x = l.args[0]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMCM_NSHIFT_RA, types::type_flags)
                v0.aux_int = int32_to_aux_int(c)
                v0.add_arg2(x, y)
                b.reset_with_control(BLOCK_ARML_TNOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMAD_DSHIFT_L_LREG {
                    break
                }
                let z = l.args[2]
                let x = l.args[0]
                let y = l.args[1]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMCM_NSHIFT_L_LREG, types::type_flags)
                v0.add_arg3(x, y, z)
                b.reset_with_control(BLOCK_ARML_TNOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMAD_DSHIFT_R_LREG {
                    break
                }
                let z = l.args[2]
                let x = l.args[0]
                let y = l.args[1]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMCM_NSHIFT_R_LREG, types::type_flags)
                v0.add_arg3(x, y, z)
                b.reset_with_control(BLOCK_ARML_TNOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMAD_DSHIFT_R_AREG {
                    break
                }
                let z = l.args[2]
                let x = l.args[0]
                let y = l.args[1]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMCM_NSHIFT_R_AREG, types::type_flags)
                v0.add_arg3(x, y, z)
                b.reset_with_control(BLOCK_ARML_TNOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMAND {
                    break
                }
                _ = l.args[1]
                let mutable l_0 = l.args[0]
                let mutable l_1 = l.args[1]
                {
                    let mutable i0 = 0
                    while i0 <= 1 {
                        let x = l_0
                        let y = l_1
                        if not (l.uses == 1) {
                            (i0, l_0, l_1) = (i0 + 1, l_1, l_0)
                            continue
                        }
                        let mutable v0 = b.new_value0(v_0.pos, OP_ARMTST, types::type_flags)
                        v0.add_arg2(x, y)
                        b.reset_with_control(BLOCK_ARML_TNOOV, v0)
                        return true
                        (i0, l_0, l_1) = (i0 + 1, l_1, l_0)
                    }
                }
                break
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMAN_DCONST {
                    break
                }
                let c = aux_int_to_int32(l.aux_int)
                let x = l.args[0]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMTS_TCONST, types::type_flags)
                v0.aux_int = int32_to_aux_int(c)
                v0.add_arg(x)
                b.reset_with_control(BLOCK_ARML_TNOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMAN_DSHIFT_LL {
                    break
                }
                let c = aux_int_to_int32(l.aux_int)
                let y = l.args[1]
                let x = l.args[0]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMTS_TSHIFT_LL, types::type_flags)
                v0.aux_int = int32_to_aux_int(c)
                v0.add_arg2(x, y)
                b.reset_with_control(BLOCK_ARML_TNOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMAN_DSHIFT_RL {
                    break
                }
                let c = aux_int_to_int32(l.aux_int)
                let y = l.args[1]
                let x = l.args[0]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMTS_TSHIFT_RL, types::type_flags)
                v0.aux_int = int32_to_aux_int(c)
                v0.add_arg2(x, y)
                b.reset_with_control(BLOCK_ARML_TNOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMAN_DSHIFT_RA {
                    break
                }
                let c = aux_int_to_int32(l.aux_int)
                let y = l.args[1]
                let x = l.args[0]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMTS_TSHIFT_RA, types::type_flags)
                v0.aux_int = int32_to_aux_int(c)
                v0.add_arg2(x, y)
                b.reset_with_control(BLOCK_ARML_TNOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMAN_DSHIFT_L_LREG {
                    break
                }
                let z = l.args[2]
                let x = l.args[0]
                let y = l.args[1]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMTS_TSHIFT_L_LREG, types::type_flags)
                v0.add_arg3(x, y, z)
                b.reset_with_control(BLOCK_ARML_TNOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMAN_DSHIFT_R_LREG {
                    break
                }
                let z = l.args[2]
                let x = l.args[0]
                let y = l.args[1]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMTS_TSHIFT_R_LREG, types::type_flags)
                v0.add_arg3(x, y, z)
                b.reset_with_control(BLOCK_ARML_TNOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMAN_DSHIFT_R_AREG {
                    break
                }
                let z = l.args[2]
                let x = l.args[0]
                let y = l.args[1]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMTS_TSHIFT_R_AREG, types::type_flags)
                v0.add_arg3(x, y, z)
                b.reset_with_control(BLOCK_ARML_TNOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMXOR {
                    break
                }
                _ = l.args[1]
                let mutable l_0 = l.args[0]
                let mutable l_1 = l.args[1]
                {
                    let mutable i0 = 0
                    while i0 <= 1 {
                        let x = l_0
                        let y = l_1
                        if not (l.uses == 1) {
                            (i0, l_0, l_1) = (i0 + 1, l_1, l_0)
                            continue
                        }
                        let mutable v0 = b.new_value0(v_0.pos, OP_ARMTEQ, types::type_flags)
                        v0.add_arg2(x, y)
                        b.reset_with_control(BLOCK_ARML_TNOOV, v0)
                        return true
                        (i0, l_0, l_1) = (i0 + 1, l_1, l_0)
                    }
                }
                break
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMXO_RCONST {
                    break
                }
                let c = aux_int_to_int32(l.aux_int)
                let x = l.args[0]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMTE_QCONST, types::type_flags)
                v0.aux_int = int32_to_aux_int(c)
                v0.add_arg(x)
                b.reset_with_control(BLOCK_ARML_TNOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMXO_RSHIFT_LL {
                    break
                }
                let c = aux_int_to_int32(l.aux_int)
                let y = l.args[1]
                let x = l.args[0]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMTE_QSHIFT_LL, types::type_flags)
                v0.aux_int = int32_to_aux_int(c)
                v0.add_arg2(x, y)
                b.reset_with_control(BLOCK_ARML_TNOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMXO_RSHIFT_RL {
                    break
                }
                let c = aux_int_to_int32(l.aux_int)
                let y = l.args[1]
                let x = l.args[0]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMTE_QSHIFT_RL, types::type_flags)
                v0.aux_int = int32_to_aux_int(c)
                v0.add_arg2(x, y)
                b.reset_with_control(BLOCK_ARML_TNOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMXO_RSHIFT_RA {
                    break
                }
                let c = aux_int_to_int32(l.aux_int)
                let y = l.args[1]
                let x = l.args[0]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMTE_QSHIFT_RA, types::type_flags)
                v0.aux_int = int32_to_aux_int(c)
                v0.add_arg2(x, y)
                b.reset_with_control(BLOCK_ARML_TNOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMXO_RSHIFT_L_LREG {
                    break
                }
                let z = l.args[2]
                let x = l.args[0]
                let y = l.args[1]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMTE_QSHIFT_L_LREG, types::type_flags)
                v0.add_arg3(x, y, z)
                b.reset_with_control(BLOCK_ARML_TNOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMXO_RSHIFT_R_LREG {
                    break
                }
                let z = l.args[2]
                let x = l.args[0]
                let y = l.args[1]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMTE_QSHIFT_R_LREG, types::type_flags)
                v0.add_arg3(x, y, z)
                b.reset_with_control(BLOCK_ARML_TNOOV, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMXO_RSHIFT_R_AREG {
                    break
                }
                let z = l.args[2]
                let x = l.args[0]
                let y = l.args[1]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMTE_QSHIFT_R_AREG, types::type_flags)
                v0.add_arg3(x, y, z)
                b.reset_with_control(BLOCK_ARML_TNOOV, v0)
                return true
            }
        }
        BLOCK_ARML_TNOOV => {
            while b.controls[0].op == OP_ARM_FLAG_CONSTANT {
                let v_0 = b.controls[0]
                let fc = aux_int_to_flag_constant(v_0.aux_int)
                if not fc.lt_noov() {
                    break
                }
                b.reset(BLOCK_FIRST)
                return true
            }
            while b.controls[0].op == OP_ARM_FLAG_CONSTANT {
                let v_0 = b.controls[0]
                let fc = aux_int_to_flag_constant(v_0.aux_int)
                if not (not fc.lt_noov()) {
                    break
                }
                b.reset(BLOCK_FIRST)
                b.swap_successors()
                return true
            }
            while b.controls[0].op == OP_ARM_INVERT_FLAGS {
                let v_0 = b.controls[0]
                let cmp = v_0.args[0]
                b.reset_with_control(BLOCK_ARMG_TNOOV, cmp)
                return true
            }
        }
        BLOCK_ARMNE => {
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let v_0_0 = v_0.args[0]
                if v_0_0.op != OP_ARM_EQUAL {
                    break
                }
                let cc = v_0_0.args[0]
                b.reset_with_control(BLOCK_ARMEQ, cc)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let v_0_0 = v_0.args[0]
                if v_0_0.op != OP_ARM_NOT_EQUAL {
                    break
                }
                let cc = v_0_0.args[0]
                b.reset_with_control(BLOCK_ARMNE, cc)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let v_0_0 = v_0.args[0]
                if v_0_0.op != OP_ARM_LESS_THAN {
                    break
                }
                let cc = v_0_0.args[0]
                b.reset_with_control(BLOCK_ARMLT, cc)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let v_0_0 = v_0.args[0]
                if v_0_0.op != OP_ARM_LESS_THAN_U {
                    break
                }
                let cc = v_0_0.args[0]
                b.reset_with_control(BLOCK_ARMULT, cc)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let v_0_0 = v_0.args[0]
                if v_0_0.op != OP_ARM_LESS_EQUAL {
                    break
                }
                let cc = v_0_0.args[0]
                b.reset_with_control(BLOCK_ARMLE, cc)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let v_0_0 = v_0.args[0]
                if v_0_0.op != OP_ARM_LESS_EQUAL_U {
                    break
                }
                let cc = v_0_0.args[0]
                b.reset_with_control(BLOCK_ARMULE, cc)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let v_0_0 = v_0.args[0]
                if v_0_0.op != OP_ARM_GREATER_THAN {
                    break
                }
                let cc = v_0_0.args[0]
                b.reset_with_control(BLOCK_ARMGT, cc)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let v_0_0 = v_0.args[0]
                if v_0_0.op != OP_ARM_GREATER_THAN_U {
                    break
                }
                let cc = v_0_0.args[0]
                b.reset_with_control(BLOCK_ARMUGT, cc)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let v_0_0 = v_0.args[0]
                if v_0_0.op != OP_ARM_GREATER_EQUAL {
                    break
                }
                let cc = v_0_0.args[0]
                b.reset_with_control(BLOCK_ARMGE, cc)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let v_0_0 = v_0.args[0]
                if v_0_0.op != OP_ARM_GREATER_EQUAL_U {
                    break
                }
                let cc = v_0_0.args[0]
                b.reset_with_control(BLOCK_ARMUGE, cc)
                return true
            }
            while b.controls[0].op == OP_ARM_FLAG_CONSTANT {
                let v_0 = b.controls[0]
                let fc = aux_int_to_flag_constant(v_0.aux_int)
                if not fc.ne() {
                    break
                }
                b.reset(BLOCK_FIRST)
                return true
            }
            while b.controls[0].op == OP_ARM_FLAG_CONSTANT {
                let v_0 = b.controls[0]
                let fc = aux_int_to_flag_constant(v_0.aux_int)
                if not (not fc.ne()) {
                    break
                }
                b.reset(BLOCK_FIRST)
                b.swap_successors()
                return true
            }
            while b.controls[0].op == OP_ARM_INVERT_FLAGS {
                let v_0 = b.controls[0]
                let cmp = v_0.args[0]
                b.reset_with_control(BLOCK_ARMNE, cmp)
                return true
            }
            while b.controls[0].op == OP_ARMCMP {
                let v_0 = b.controls[0]
                _ = v_0.args[1]
                let x = v_0.args[0]
                let v_0_1 = v_0.args[1]
                if v_0_1.op != OP_ARMRS_BCONST or aux_int_to_int32(v_0_1.aux_int) != 0 {
                    break
                }
                let y = v_0_1.args[0]
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMCMN, types::type_flags)
                v0.add_arg2(x, y)
                b.reset_with_control(BLOCK_ARMNE, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCMN {
                let v_0 = b.controls[0]
                _ = v_0.args[1]
                let mutable v_0_0 = v_0.args[0]
                let mutable v_0_1 = v_0.args[1]
                {
                    let mutable i0 = 0
                    while i0 <= 1 {
                        let x = v_0_0
                        if v_0_1.op != OP_ARMRS_BCONST or aux_int_to_int32(v_0_1.aux_int) != 0 {
                            (i0, v_0_0, v_0_1) = (i0 + 1, v_0_1, v_0_0)
                            continue
                        }
                        let y = v_0_1.args[0]
                        let mutable v0 = b.new_value0(v_0.pos, OP_ARMCMP, types::type_flags)
                        v0.add_arg2(x, y)
                        b.reset_with_control(BLOCK_ARMNE, v0)
                        return true
                        (i0, v_0_0, v_0_1) = (i0 + 1, v_0_1, v_0_0)
                    }
                }
                break
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMSUB {
                    break
                }
                let y = l.args[1]
                let x = l.args[0]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMCMP, types::type_flags)
                v0.add_arg2(x, y)
                b.reset_with_control(BLOCK_ARMNE, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMMULS {
                    break
                }
                let a = l.args[2]
                let x = l.args[0]
                let y = l.args[1]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMCMP, types::type_flags)
                let mutable v1 = b.new_value0(v_0.pos, OP_ARMMUL, x.type)
                v1.add_arg2(x, y)
                v0.add_arg2(a, v1)
                b.reset_with_control(BLOCK_ARMNE, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMSU_BCONST {
                    break
                }
                let c = aux_int_to_int32(l.aux_int)
                let x = l.args[0]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMCM_PCONST, types::type_flags)
                v0.aux_int = int32_to_aux_int(c)
                v0.add_arg(x)
                b.reset_with_control(BLOCK_ARMNE, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMSU_BSHIFT_LL {
                    break
                }
                let c = aux_int_to_int32(l.aux_int)
                let y = l.args[1]
                let x = l.args[0]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMCM_PSHIFT_LL, types::type_flags)
                v0.aux_int = int32_to_aux_int(c)
                v0.add_arg2(x, y)
                b.reset_with_control(BLOCK_ARMNE, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMSU_BSHIFT_RL {
                    break
                }
                let c = aux_int_to_int32(l.aux_int)
                let y = l.args[1]
                let x = l.args[0]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMCM_PSHIFT_RL, types::type_flags)
                v0.aux_int = int32_to_aux_int(c)
                v0.add_arg2(x, y)
                b.reset_with_control(BLOCK_ARMNE, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMSU_BSHIFT_RA {
                    break
                }
                let c = aux_int_to_int32(l.aux_int)
                let y = l.args[1]
                let x = l.args[0]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMCM_PSHIFT_RA, types::type_flags)
                v0.aux_int = int32_to_aux_int(c)
                v0.add_arg2(x, y)
                b.reset_with_control(BLOCK_ARMNE, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMSU_BSHIFT_L_LREG {
                    break
                }
                let z = l.args[2]
                let x = l.args[0]
                let y = l.args[1]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMCM_PSHIFT_L_LREG, types::type_flags)
                v0.add_arg3(x, y, z)
                b.reset_with_control(BLOCK_ARMNE, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMSU_BSHIFT_R_LREG {
                    break
                }
                let z = l.args[2]
                let x = l.args[0]
                let y = l.args[1]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMCM_PSHIFT_R_LREG, types::type_flags)
                v0.add_arg3(x, y, z)
                b.reset_with_control(BLOCK_ARMNE, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMSU_BSHIFT_R_AREG {
                    break
                }
                let z = l.args[2]
                let x = l.args[0]
                let y = l.args[1]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMCM_PSHIFT_R_AREG, types::type_flags)
                v0.add_arg3(x, y, z)
                b.reset_with_control(BLOCK_ARMNE, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMADD {
                    break
                }
                _ = l.args[1]
                let mutable l_0 = l.args[0]
                let mutable l_1 = l.args[1]
                {
                    let mutable i0 = 0
                    while i0 <= 1 {
                        let x = l_0
                        let y = l_1
                        if not (l.uses == 1) {
                            (i0, l_0, l_1) = (i0 + 1, l_1, l_0)
                            continue
                        }
                        let mutable v0 = b.new_value0(v_0.pos, OP_ARMCMN, types::type_flags)
                        v0.add_arg2(x, y)
                        b.reset_with_control(BLOCK_ARMNE, v0)
                        return true
                        (i0, l_0, l_1) = (i0 + 1, l_1, l_0)
                    }
                }
                break
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMMULA {
                    break
                }
                let a = l.args[2]
                let x = l.args[0]
                let y = l.args[1]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMCMN, types::type_flags)
                let mutable v1 = b.new_value0(v_0.pos, OP_ARMMUL, x.type)
                v1.add_arg2(x, y)
                v0.add_arg2(a, v1)
                b.reset_with_control(BLOCK_ARMNE, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMAD_DCONST {
                    break
                }
                let c = aux_int_to_int32(l.aux_int)
                let x = l.args[0]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMCM_NCONST, types::type_flags)
                v0.aux_int = int32_to_aux_int(c)
                v0.add_arg(x)
                b.reset_with_control(BLOCK_ARMNE, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMAD_DSHIFT_LL {
                    break
                }
                let c = aux_int_to_int32(l.aux_int)
                let y = l.args[1]
                let x = l.args[0]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMCM_NSHIFT_LL, types::type_flags)
                v0.aux_int = int32_to_aux_int(c)
                v0.add_arg2(x, y)
                b.reset_with_control(BLOCK_ARMNE, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMAD_DSHIFT_RL {
                    break
                }
                let c = aux_int_to_int32(l.aux_int)
                let y = l.args[1]
                let x = l.args[0]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMCM_NSHIFT_RL, types::type_flags)
                v0.aux_int = int32_to_aux_int(c)
                v0.add_arg2(x, y)
                b.reset_with_control(BLOCK_ARMNE, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMAD_DSHIFT_RA {
                    break
                }
                let c = aux_int_to_int32(l.aux_int)
                let y = l.args[1]
                let x = l.args[0]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMCM_NSHIFT_RA, types::type_flags)
                v0.aux_int = int32_to_aux_int(c)
                v0.add_arg2(x, y)
                b.reset_with_control(BLOCK_ARMNE, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMAD_DSHIFT_L_LREG {
                    break
                }
                let z = l.args[2]
                let x = l.args[0]
                let y = l.args[1]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMCM_NSHIFT_L_LREG, types::type_flags)
                v0.add_arg3(x, y, z)
                b.reset_with_control(BLOCK_ARMNE, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMAD_DSHIFT_R_LREG {
                    break
                }
                let z = l.args[2]
                let x = l.args[0]
                let y = l.args[1]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMCM_NSHIFT_R_LREG, types::type_flags)
                v0.add_arg3(x, y, z)
                b.reset_with_control(BLOCK_ARMNE, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMAD_DSHIFT_R_AREG {
                    break
                }
                let z = l.args[2]
                let x = l.args[0]
                let y = l.args[1]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMCM_NSHIFT_R_AREG, types::type_flags)
                v0.add_arg3(x, y, z)
                b.reset_with_control(BLOCK_ARMNE, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMAND {
                    break
                }
                _ = l.args[1]
                let mutable l_0 = l.args[0]
                let mutable l_1 = l.args[1]
                {
                    let mutable i0 = 0
                    while i0 <= 1 {
                        let x = l_0
                        let y = l_1
                        if not (l.uses == 1) {
                            (i0, l_0, l_1) = (i0 + 1, l_1, l_0)
                            continue
                        }
                        let mutable v0 = b.new_value0(v_0.pos, OP_ARMTST, types::type_flags)
                        v0.add_arg2(x, y)
                        b.reset_with_control(BLOCK_ARMNE, v0)
                        return true
                        (i0, l_0, l_1) = (i0 + 1, l_1, l_0)
                    }
                }
                break
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMAN_DCONST {
                    break
                }
                let c = aux_int_to_int32(l.aux_int)
                let x = l.args[0]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMTS_TCONST, types::type_flags)
                v0.aux_int = int32_to_aux_int(c)
                v0.add_arg(x)
                b.reset_with_control(BLOCK_ARMNE, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMAN_DSHIFT_LL {
                    break
                }
                let c = aux_int_to_int32(l.aux_int)
                let y = l.args[1]
                let x = l.args[0]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMTS_TSHIFT_LL, types::type_flags)
                v0.aux_int = int32_to_aux_int(c)
                v0.add_arg2(x, y)
                b.reset_with_control(BLOCK_ARMNE, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMAN_DSHIFT_RL {
                    break
                }
                let c = aux_int_to_int32(l.aux_int)
                let y = l.args[1]
                let x = l.args[0]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMTS_TSHIFT_RL, types::type_flags)
                v0.aux_int = int32_to_aux_int(c)
                v0.add_arg2(x, y)
                b.reset_with_control(BLOCK_ARMNE, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMAN_DSHIFT_RA {
                    break
                }
                let c = aux_int_to_int32(l.aux_int)
                let y = l.args[1]
                let x = l.args[0]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMTS_TSHIFT_RA, types::type_flags)
                v0.aux_int = int32_to_aux_int(c)
                v0.add_arg2(x, y)
                b.reset_with_control(BLOCK_ARMNE, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMAN_DSHIFT_L_LREG {
                    break
                }
                let z = l.args[2]
                let x = l.args[0]
                let y = l.args[1]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMTS_TSHIFT_L_LREG, types::type_flags)
                v0.add_arg3(x, y, z)
                b.reset_with_control(BLOCK_ARMNE, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMAN_DSHIFT_R_LREG {
                    break
                }
                let z = l.args[2]
                let x = l.args[0]
                let y = l.args[1]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMTS_TSHIFT_R_LREG, types::type_flags)
                v0.add_arg3(x, y, z)
                b.reset_with_control(BLOCK_ARMNE, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMAN_DSHIFT_R_AREG {
                    break
                }
                let z = l.args[2]
                let x = l.args[0]
                let y = l.args[1]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMTS_TSHIFT_R_AREG, types::type_flags)
                v0.add_arg3(x, y, z)
                b.reset_with_control(BLOCK_ARMNE, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMXOR {
                    break
                }
                _ = l.args[1]
                let mutable l_0 = l.args[0]
                let mutable l_1 = l.args[1]
                {
                    let mutable i0 = 0
                    while i0 <= 1 {
                        let x = l_0
                        let y = l_1
                        if not (l.uses == 1) {
                            (i0, l_0, l_1) = (i0 + 1, l_1, l_0)
                            continue
                        }
                        let mutable v0 = b.new_value0(v_0.pos, OP_ARMTEQ, types::type_flags)
                        v0.add_arg2(x, y)
                        b.reset_with_control(BLOCK_ARMNE, v0)
                        return true
                        (i0, l_0, l_1) = (i0 + 1, l_1, l_0)
                    }
                }
                break
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMXO_RCONST {
                    break
                }
                let c = aux_int_to_int32(l.aux_int)
                let x = l.args[0]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMTE_QCONST, types::type_flags)
                v0.aux_int = int32_to_aux_int(c)
                v0.add_arg(x)
                b.reset_with_control(BLOCK_ARMNE, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMXO_RSHIFT_LL {
                    break
                }
                let c = aux_int_to_int32(l.aux_int)
                let y = l.args[1]
                let x = l.args[0]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMTE_QSHIFT_LL, types::type_flags)
                v0.aux_int = int32_to_aux_int(c)
                v0.add_arg2(x, y)
                b.reset_with_control(BLOCK_ARMNE, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMXO_RSHIFT_RL {
                    break
                }
                let c = aux_int_to_int32(l.aux_int)
                let y = l.args[1]
                let x = l.args[0]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMTE_QSHIFT_RL, types::type_flags)
                v0.aux_int = int32_to_aux_int(c)
                v0.add_arg2(x, y)
                b.reset_with_control(BLOCK_ARMNE, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMXO_RSHIFT_RA {
                    break
                }
                let c = aux_int_to_int32(l.aux_int)
                let y = l.args[1]
                let x = l.args[0]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMTE_QSHIFT_RA, types::type_flags)
                v0.aux_int = int32_to_aux_int(c)
                v0.add_arg2(x, y)
                b.reset_with_control(BLOCK_ARMNE, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMXO_RSHIFT_L_LREG {
                    break
                }
                let z = l.args[2]
                let x = l.args[0]
                let y = l.args[1]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMTE_QSHIFT_L_LREG, types::type_flags)
                v0.add_arg3(x, y, z)
                b.reset_with_control(BLOCK_ARMNE, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMXO_RSHIFT_R_LREG {
                    break
                }
                let z = l.args[2]
                let x = l.args[0]
                let y = l.args[1]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMTE_QSHIFT_R_LREG, types::type_flags)
                v0.add_arg3(x, y, z)
                b.reset_with_control(BLOCK_ARMNE, v0)
                return true
            }
            while b.controls[0].op == OP_ARMCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 0 {
                    break
                }
                let l = v_0.args[0]
                if l.op != OP_ARMXO_RSHIFT_R_AREG {
                    break
                }
                let z = l.args[2]
                let x = l.args[0]
                let y = l.args[1]
                if not (l.uses == 1) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_ARMTE_QSHIFT_R_AREG, types::type_flags)
                v0.add_arg3(x, y, z)
                b.reset_with_control(BLOCK_ARMNE, v0)
                return true
            }
        }
        BLOCK_ARMUGE => {
            while b.controls[0].op == OP_ARM_FLAG_CONSTANT {
                let v_0 = b.controls[0]
                let fc = aux_int_to_flag_constant(v_0.aux_int)
                if not fc.uge() {
                    break
                }
                b.reset(BLOCK_FIRST)
                return true
            }
            while b.controls[0].op == OP_ARM_FLAG_CONSTANT {
                let v_0 = b.controls[0]
                let fc = aux_int_to_flag_constant(v_0.aux_int)
                if not (not fc.uge()) {
                    break
                }
                b.reset(BLOCK_FIRST)
                b.swap_successors()
                return true
            }
            while b.controls[0].op == OP_ARM_INVERT_FLAGS {
                let v_0 = b.controls[0]
                let cmp = v_0.args[0]
                b.reset_with_control(BLOCK_ARMULE, cmp)
                return true
            }
        }
        BLOCK_ARMUGT => {
            while b.controls[0].op == OP_ARM_FLAG_CONSTANT {
                let v_0 = b.controls[0]
                let fc = aux_int_to_flag_constant(v_0.aux_int)
                if not fc.ugt() {
                    break
                }
                b.reset(BLOCK_FIRST)
                return true
            }
            while b.controls[0].op == OP_ARM_FLAG_CONSTANT {
                let v_0 = b.controls[0]
                let fc = aux_int_to_flag_constant(v_0.aux_int)
                if not (not fc.ugt()) {
                    break
                }
                b.reset(BLOCK_FIRST)
                b.swap_successors()
                return true
            }
            while b.controls[0].op == OP_ARM_INVERT_FLAGS {
                let v_0 = b.controls[0]
                let cmp = v_0.args[0]
                b.reset_with_control(BLOCK_ARMULT, cmp)
                return true
            }
        }
        BLOCK_ARMULE => {
            while b.controls[0].op == OP_ARM_FLAG_CONSTANT {
                let v_0 = b.controls[0]
                let fc = aux_int_to_flag_constant(v_0.aux_int)
                if not fc.ule() {
                    break
                }
                b.reset(BLOCK_FIRST)
                return true
            }
            while b.controls[0].op == OP_ARM_FLAG_CONSTANT {
                let v_0 = b.controls[0]
                let fc = aux_int_to_flag_constant(v_0.aux_int)
                if not (not fc.ule()) {
                    break
                }
                b.reset(BLOCK_FIRST)
                b.swap_successors()
                return true
            }
            while b.controls[0].op == OP_ARM_INVERT_FLAGS {
                let v_0 = b.controls[0]
                let cmp = v_0.args[0]
                b.reset_with_control(BLOCK_ARMUGE, cmp)
                return true
            }
        }
        BLOCK_ARMULT => {
            while b.controls[0].op == OP_ARM_FLAG_CONSTANT {
                let v_0 = b.controls[0]
                let fc = aux_int_to_flag_constant(v_0.aux_int)
                if not fc.ult() {
                    break
                }
                b.reset(BLOCK_FIRST)
                return true
            }
            while b.controls[0].op == OP_ARM_FLAG_CONSTANT {
                let v_0 = b.controls[0]
                let fc = aux_int_to_flag_constant(v_0.aux_int)
                if not (not fc.ult()) {
                    break
                }
                b.reset(BLOCK_FIRST)
                b.swap_successors()
                return true
            }
            while b.controls[0].op == OP_ARM_INVERT_FLAGS {
                let v_0 = b.controls[0]
                let cmp = v_0.args[0]
                b.reset_with_control(BLOCK_ARMUGT, cmp)
                return true
            }
        }
    }
    return false
}
