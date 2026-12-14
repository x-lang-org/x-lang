// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/arch/arm64/arm64asm/decode.go
module arm64asm

import encoding.binary
import fmt

type InstArgs = [InstArg; 5]

// An instFormat describes the format of an instruction encoding.
// An instruction with 32-bit value x matches the format if x&mask == value
// and the predicator: canDecode(x) return true.
struct InstFormat {
    mask: uint32,
    value: uint32,
    op: Op,
    args: InstArgs,
    can_decode: (uint32) -> boolean,
}

let err_short = fmt::errorf("truncated instruction")

let err_unknown = fmt::errorf("unknown instruction")

let mutable decoder_cover: [boolean] = nil

function init() {
    decoder_cover = ([boolean])::with_length(inst_formats.length())
}

// decode decodes the 4 bytes in src as a single instruction.
export function decode(src: [byte]) -> (Inst, Error) {
    let mutable inst = Inst {}
    if src.length() < 4 {
        return (Inst {}, err_short)
    }
    let x = binary::little_endian.uint32(src)
    label 'search:
    for i in 0..<inst_formats.length() {
        let f = &inst_formats[i]
        if x & f.mask != f.value {
            continue
        }
        if f.can_decode != nil and not f.can_decode(x) {
            continue
        }
        let mutable args: Args = Args::zero()
        for (j, aop) in f.args {
            if aop == 0 {
                break
            }
            let arg = decode_arg(aop, x)
            if arg == nil {
                continue 'search
            }
            args[j] = arg
        }
        decoder_cover[i] = true
        inst = Inst { op: f.op, args: args, enc: x }
        return (inst, nil)
    }
    return (Inst {}, err_unknown)
}

// decode_arg decodes the arg described by aop from the instruction bits x.
// It returns nil if x cannot be decoded according to aop.
function decode_arg(aop: InstArg, x: uint32) -> Arg {
    when aop is {
        ARG_DA => {
            return D0 + (((x >> 10) & ((1 << 5) - 1)) as Reg)
        }
        ARG_DD => {
            return D0 + ((x & ((1 << 5) - 1)) as Reg)
        }
        ARG_DM => {
            return D0 + (((x >> 16) & ((1 << 5) - 1)) as Reg)
        }
        ARG_DN => {
            return D0 + (((x >> 5) & ((1 << 5) - 1)) as Reg)
        }
        ARG_HD => {
            return H0 + ((x & ((1 << 5) - 1)) as Reg)
        }
        ARG_HN => {
            return H0 + (((x >> 5) & ((1 << 5) - 1)) as Reg)
        }
        ARG_I_ADD_SUB => {
            let imm12 = (x >> 10) & ((1 << 12) - 1)
            let mutable shift = (x >> 22) & ((1 << 2) - 1)
            if shift > 1 {
                return nil
            }
            shift = shift * 12
            return ImmShift { imm: imm12 as uint16, shift: shift as uint8 }
        }
        ARG_SA => {
            return S0 + (((x >> 10) & ((1 << 5) - 1)) as Reg)
        }
        ARG_SD => {
            return S0 + ((x & ((1 << 5) - 1)) as Reg)
        }
        ARG_SM => {
            return S0 + (((x >> 16) & ((1 << 5) - 1)) as Reg)
        }
        ARG_SN => {
            return S0 + (((x >> 5) & ((1 << 5) - 1)) as Reg)
        }
        ARG_WA => {
            return W0 + (((x >> 10) & ((1 << 5) - 1)) as Reg)
        }
        ARG_WD => {
            return W0 + ((x & ((1 << 5) - 1)) as Reg)
        }
        ARG_WDS => {
            return (W0 as RegSP) + ((x & ((1 << 5) - 1)) as RegSP)
        }
        ARG_WM => {
            return W0 + (((x >> 16) & ((1 << 5) - 1)) as Reg)
        }
        ARG_RM_EXTEND_UXTB_0_UXTH_1_UXTW_2_LSL_UXTX_3_SXTB_4_SXTH_5_SXTW_6_SXTX_7_0_4 => {
            return handle_extended_register(x, true)
        }
        ARG_WM_EXTEND_UXTB_0_UXTH_1_LSL_UXTW_2_UXTX_3_SXTB_4_SXTH_5_SXTW_6_SXTX_7_0_4 => {
            return handle_extended_register(x, false)
        }
        ARG_WN => {
            return W0 + (((x >> 5) & ((1 << 5) - 1)) as Reg)
        }
        ARG_WNS => {
            return (W0 as RegSP) + (((x >> 5) & ((1 << 5) - 1)) as RegSP)
        }
        ARG_XA => {
            return X0 + (((x >> 10) & ((1 << 5) - 1)) as Reg)
        }
        ARG_XD => {
            return X0 + ((x & ((1 << 5) - 1)) as Reg)
        }
        ARG_XDS => {
            return (X0 as RegSP) + ((x & ((1 << 5) - 1)) as RegSP)
        }
        ARG_XM => {
            return X0 + (((x >> 16) & ((1 << 5) - 1)) as Reg)
        }
        ARG_WM_SHIFT_LSL_0_LSR_1_ASR_2_0_31 => {
            return handle_immediate_shifted_register(x, 31, true, false)
        }
        ARG_WM_SHIFT_LSL_0_LSR_1_ASR_2_ROR_3_0_31 => {
            return handle_immediate_shifted_register(x, 31, true, true)
        }
        ARG_XM_SHIFT_LSL_0_LSR_1_ASR_2_0_63 => {
            return handle_immediate_shifted_register(x, 63, false, false)
        }
        ARG_XM_SHIFT_LSL_0_LSR_1_ASR_2_ROR_3_0_63 => {
            return handle_immediate_shifted_register(x, 63, false, true)
        }
        ARG_XN => {
            return X0 + (((x >> 5) & ((1 << 5) - 1)) as Reg)
        }
        ARG_XNS => {
            return (X0 as RegSP) + (((x >> 5) & ((1 << 5) - 1)) as RegSP)
        }
        ARG_SLABEL_IMM14_2 => {
            let imm14 = (x >> 5) & ((1 << 14) - 1)
            return (((imm14 as int64) << 2 << 48) >> 48) as PCRel
        }
        ARG_SLABEL_IMM19_2 => {
            let imm19 = (x >> 5) & ((1 << 19) - 1)
            return (((imm19 as int64) << 2 << 43) >> 43) as PCRel
        }
        ARG_SLABEL_IMM26_2 => {
            let imm26 = x & ((1 << 26) - 1)
            return (((imm26 as int64) << 2 << 36) >> 36) as PCRel
        }
        ARG_SLABEL_IMMHI_IMMLO_0 => {
            let immhi = (x >> 5) & ((1 << 19) - 1)
            let immlo = (x >> 29) & ((1 << 2) - 1)
            let immhilo = (immhi << 2) | immlo
            return (((immhilo as int64) << 43) >> 43) as PCRel
        }
        ARG_SLABEL_IMMHI_IMMLO_12 => {
            let immhi = (x >> 5) & ((1 << 19) - 1)
            let immlo = (x >> 29) & ((1 << 2) - 1)
            let immhilo = (immhi << 2) | immlo
            return (((immhilo as int64) << 12 << 31) >> 31) as PCRel
        }
        ARG_XNS_MEM => {
            let rn = (X0 as RegSP) + (((x >> 5) & ((1 << 5) - 1)) as RegSP)
            return MemImmediate { base: rn, mode: ADDR_OFFSET, imm: 0 }
        }
        ARG_XNS_MEM_EXTEND_M_UXTW_2_LSL_3_SXTW_6_SXTX_7_0_0_1_1 => {
            return handle_mem_extend(x, 1, false)
        }
        ARG_XNS_MEM_EXTEND_M_UXTW_2_LSL_3_SXTW_6_SXTX_7_0_0_2_1 => {
            return handle_mem_extend(x, 2, false)
        }
        ARG_XNS_MEM_EXTEND_M_UXTW_2_LSL_3_SXTW_6_SXTX_7_0_0_3_1 => {
            return handle_mem_extend(x, 3, false)
        }
        ARG_XNS_MEM_EXTEND_M_UXTW_2_LSL_3_SXTW_6_SXTX_7_ABSENT_0_0_1 => {
            return handle_mem_extend(x, 1, true)
        }
        ARG_XNS_MEM_OPTIONAL_IMM12_1_UNSIGNED => {
            let rn = (X0 as RegSP) + (((x >> 5) & ((1 << 5) - 1)) as RegSP)
            let imm12 = (x >> 10) & ((1 << 12) - 1)
            return MemImmediate { base: rn, mode: ADDR_OFFSET, imm: imm12 as int32 }
        }
        ARG_XNS_MEM_OPTIONAL_IMM12_2_UNSIGNED => {
            let rn = (X0 as RegSP) + (((x >> 5) & ((1 << 5) - 1)) as RegSP)
            let imm12 = (x >> 10) & ((1 << 12) - 1)
            return MemImmediate { base: rn, mode: ADDR_OFFSET, imm: (imm12 << 1) as int32 }
        }
        ARG_XNS_MEM_OPTIONAL_IMM12_4_UNSIGNED => {
            let rn = (X0 as RegSP) + (((x >> 5) & ((1 << 5) - 1)) as RegSP)
            let imm12 = (x >> 10) & ((1 << 12) - 1)
            return MemImmediate { base: rn, mode: ADDR_OFFSET, imm: (imm12 << 2) as int32 }
        }
        ARG_XNS_MEM_OPTIONAL_IMM12_8_UNSIGNED => {
            let rn = (X0 as RegSP) + (((x >> 5) & ((1 << 5) - 1)) as RegSP)
            let imm12 = (x >> 10) & ((1 << 12) - 1)
            return MemImmediate { base: rn, mode: ADDR_OFFSET, imm: (imm12 << 3) as int32 }
        }
        ARG_XNS_MEM_OPTIONAL_IMM7_4_SIGNED => {
            let rn = (X0 as RegSP) + (((x >> 5) & ((1 << 5) - 1)) as RegSP)
            let imm7 = (x >> 15) & ((1 << 7) - 1)
            return MemImmediate { base: rn, mode: ADDR_OFFSET, imm: (((imm7 << 2) as int32) << 23) >> 23 }
        }
        ARG_XNS_MEM_OPTIONAL_IMM7_8_SIGNED => {
            let rn = (X0 as RegSP) + (((x >> 5) & ((1 << 5) - 1)) as RegSP)
            let imm7 = (x >> 15) & ((1 << 7) - 1)
            return MemImmediate { base: rn, mode: ADDR_OFFSET, imm: (((imm7 << 3) as int32) << 22) >> 22 }
        }
        ARG_XNS_MEM_OPTIONAL_IMM9_1_SIGNED => {
            let rn = (X0 as RegSP) + (((x >> 5) & ((1 << 5) - 1)) as RegSP)
            let imm9 = (x >> 12) & ((1 << 9) - 1)
            return MemImmediate { base: rn, mode: ADDR_OFFSET, imm: ((imm9 as int32) << 23) >> 23 }
        }
        ARG_XNS_MEM_POST_IMM7_4_SIGNED => {
            let rn = (X0 as RegSP) + (((x >> 5) & ((1 << 5) - 1)) as RegSP)
            let imm7 = (x >> 15) & ((1 << 7) - 1)
            return MemImmediate { base: rn, mode: ADDR_POST_INDEX, imm: (((imm7 << 2) as int32) << 23) >> 23 }
        }
        ARG_XNS_MEM_POST_IMM7_8_SIGNED => {
            let rn = (X0 as RegSP) + (((x >> 5) & ((1 << 5) - 1)) as RegSP)
            let imm7 = (x >> 15) & ((1 << 7) - 1)
            return MemImmediate { base: rn, mode: ADDR_POST_INDEX, imm: (((imm7 << 3) as int32) << 22) >> 22 }
        }
        ARG_XNS_MEM_POST_IMM9_1_SIGNED => {
            let rn = (X0 as RegSP) + (((x >> 5) & ((1 << 5) - 1)) as RegSP)
            let imm9 = (x >> 12) & ((1 << 9) - 1)
            return MemImmediate { base: rn, mode: ADDR_POST_INDEX, imm: ((imm9 as int32) << 23) >> 23 }
        }
        ARG_XNS_MEM_WB_IMM7_4_SIGNED => {
            let rn = (X0 as RegSP) + (((x >> 5) & ((1 << 5) - 1)) as RegSP)
            let imm7 = (x >> 15) & ((1 << 7) - 1)
            return MemImmediate { base: rn, mode: ADDR_PRE_INDEX, imm: (((imm7 << 2) as int32) << 23) >> 23 }
        }
        ARG_XNS_MEM_WB_IMM7_8_SIGNED => {
            let rn = (X0 as RegSP) + (((x >> 5) & ((1 << 5) - 1)) as RegSP)
            let imm7 = (x >> 15) & ((1 << 7) - 1)
            return MemImmediate { base: rn, mode: ADDR_PRE_INDEX, imm: (((imm7 << 3) as int32) << 22) >> 22 }
        }
        ARG_XNS_MEM_WB_IMM9_1_SIGNED => {
            let rn = (X0 as RegSP) + (((x >> 5) & ((1 << 5) - 1)) as RegSP)
            let imm9 = (x >> 12) & ((1 << 9) - 1)
            return MemImmediate { base: rn, mode: ADDR_PRE_INDEX, imm: ((imm9 as int32) << 23) >> 23 }
        }
        ARG_WS => {
            return W0 + (((x >> 16) & ((1 << 5) - 1)) as Reg)
        }
        ARG_WT => {
            return W0 + ((x & ((1 << 5) - 1)) as Reg)
        }
        ARG_WT2 => {
            return W0 + (((x >> 10) & ((1 << 5) - 1)) as Reg)
        }
        ARG_XS => {
            return X0 + (((x >> 16) & ((1 << 5) - 1)) as Reg)
        }
        ARG_XT => {
            return X0 + ((x & ((1 << 5) - 1)) as Reg)
        }
        ARG_XT2 => {
            return X0 + (((x >> 10) & ((1 << 5) - 1)) as Reg)
        }
        ARG_IMMEDIATE_0_127_C_RM_OP2 => {
            let crm_op2 = (x >> 5) & ((1 << 7) - 1)
            return crm_op2 as Imm_hint
        }
        ARG_IMMEDIATE_0_15_C_RM => {
            let crm = (x >> 8) & ((1 << 4) - 1)
            return Imm { imm: crm, decimal: false }
        }
        ARG_IMMEDIATE_0_15_NZCV => {
            let nzcv = x & ((1 << 4) - 1)
            return Imm { imm: nzcv, decimal: false }
        }
        ARG_IMMEDIATE_0_31_IMM5 => {
            let imm5 = (x >> 16) & ((1 << 5) - 1)
            return Imm { imm: imm5, decimal: false }
        }
        ARG_IMMEDIATE_0_31_IMMR => {
            let immr = (x >> 16) & ((1 << 6) - 1)
            if immr > 31 {
                return nil
            }
            return Imm { imm: immr, decimal: false }
        }
        ARG_IMMEDIATE_0_31_IMMS => {
            let imms = (x >> 10) & ((1 << 6) - 1)
            if imms > 31 {
                return nil
            }
            return Imm { imm: imms, decimal: true }
        }
        ARG_IMMEDIATE_0_63_B5_B40 => {
            let b5 = (x >> 31) & 1
            let b40 = (x >> 19) & ((1 << 5) - 1)
            return Imm { imm: (b5 << 5) | b40, decimal: true }
        }
        ARG_IMMEDIATE_0_63_IMMR => {
            let immr = (x >> 16) & ((1 << 6) - 1)
            return Imm { imm: immr, decimal: false }
        }
        ARG_IMMEDIATE_0_63_IMMS => {
            let imms = (x >> 10) & ((1 << 6) - 1)
            return Imm { imm: imms, decimal: true }
        }
        ARG_IMMEDIATE_0_65535_IMM16 => {
            let imm16 = (x >> 5) & ((1 << 16) - 1)
            return Imm { imm: imm16, decimal: false }
        }
        ARG_IMMEDIATE_0_7_OP1 => {
            let op1 = (x >> 16) & ((1 << 3) - 1)
            return Imm { imm: op1, decimal: true }
        }
        ARG_IMMEDIATE_0_7_OP2 => {
            let op2 = (x >> 5) & ((1 << 3) - 1)
            return Imm { imm: op2, decimal: true }
        }
        ARG_IMMEDIATE_ASR_SBFM_32_M_BITFIELD_0_31_IMMR => {
            let immr = (x >> 16) & ((1 << 6) - 1)
            if immr > 31 {
                return nil
            }
            return Imm { imm: immr, decimal: true }
        }
        ARG_IMMEDIATE_ASR_SBFM_64_M_BITFIELD_0_63_IMMR => {
            let immr = (x >> 16) & ((1 << 6) - 1)
            return Imm { imm: immr, decimal: true }
        }
        ARG_IMMEDIATE_BFI_BFM_32_M_BITFIELD_LSB_32_IMMR => {
            let immr = (x >> 16) & ((1 << 6) - 1)
            if immr > 31 {
                return nil
            }
            return Imm { imm: 32 - immr, decimal: true }
        }
        ARG_IMMEDIATE_BFI_BFM_32_M_BITFIELD_WIDTH_32_IMMS => {
            let imms = (x >> 10) & ((1 << 6) - 1)
            if imms > 31 {
                return nil
            }
            return Imm { imm: imms + 1, decimal: true }
        }
        ARG_IMMEDIATE_BFI_BFM_64_M_BITFIELD_LSB_64_IMMR => {
            let immr = (x >> 16) & ((1 << 6) - 1)
            return Imm { imm: 64 - immr, decimal: true }
        }
        ARG_IMMEDIATE_BFI_BFM_64_M_BITFIELD_WIDTH_64_IMMS => {
            let imms = (x >> 10) & ((1 << 6) - 1)
            return Imm { imm: imms + 1, decimal: true }
        }
        ARG_IMMEDIATE_BFXIL_BFM_32_M_BITFIELD_LSB_32_IMMR => {
            let immr = (x >> 16) & ((1 << 6) - 1)
            if immr > 31 {
                return nil
            }
            return Imm { imm: immr, decimal: true }
        }
        ARG_IMMEDIATE_BFXIL_BFM_32_M_BITFIELD_WIDTH_32_IMMS => {
            let immr = (x >> 16) & ((1 << 6) - 1)
            let imms = (x >> 10) & ((1 << 6) - 1)
            let width = imms - immr + 1
            if width < 1 or width > 32 - immr {
                return nil
            }
            return Imm { imm: width, decimal: true }
        }
        ARG_IMMEDIATE_BFXIL_BFM_64_M_BITFIELD_LSB_64_IMMR => {
            let immr = (x >> 16) & ((1 << 6) - 1)
            return Imm { imm: immr, decimal: true }
        }
        ARG_IMMEDIATE_BFXIL_BFM_64_M_BITFIELD_WIDTH_64_IMMS => {
            let immr = (x >> 16) & ((1 << 6) - 1)
            let imms = (x >> 10) & ((1 << 6) - 1)
            let width = imms - immr + 1
            if width < 1 or width > 64 - immr {
                return nil
            }
            return Imm { imm: width, decimal: true }
        }
        ARG_IMMEDIATE_BITMASK_32_IMMS_IMMR => {
            return handle_bitmasks(x, 32)
        }
        ARG_IMMEDIATE_BITMASK_64_N_IMMS_IMMR => {
            return handle_bitmasks(x, 64)
        }
        ARG_IMMEDIATE_LSL_UBFM_32_M_BITFIELD_0_31_IMMR => {
            let imms = (x >> 10) & ((1 << 6) - 1)
            let shift = 31 - imms
            if shift > 31 {
                return nil
            }
            return Imm { imm: shift, decimal: true }
        }
        ARG_IMMEDIATE_LSL_UBFM_64_M_BITFIELD_0_63_IMMR => {
            let imms = (x >> 10) & ((1 << 6) - 1)
            let shift = 63 - imms
            if shift > 63 {
                return nil
            }
            return Imm { imm: shift, decimal: true }
        }
        ARG_IMMEDIATE_LSR_UBFM_32_M_BITFIELD_0_31_IMMR => {
            let immr = (x >> 16) & ((1 << 6) - 1)
            if immr > 31 {
                return nil
            }
            return Imm { imm: immr, decimal: true }
        }
        ARG_IMMEDIATE_LSR_UBFM_64_M_BITFIELD_0_63_IMMR => {
            let immr = (x >> 16) & ((1 << 6) - 1)
            return Imm { imm: immr, decimal: true }
        }
        ARG_IMMEDIATE_OPTIONAL_0_15_C_RM => {
            let crm = (x >> 8) & ((1 << 4) - 1)
            return crm as Imm_clrex
        }
        ARG_IMMEDIATE_OPTIONAL_0_65535_IMM16 => {
            let imm16 = (x >> 5) & ((1 << 16) - 1)
            return imm16 as Imm_dcps
        }
        ARG_IMMEDIATE_OPT_LSL_AMOUNT_16_0_16 => {
            let imm16 = (x >> 5) & ((1 << 16) - 1)
            let hw = (x >> 21) & ((1 << 2) - 1)
            let shift = hw * 16
            if shift > 16 {
                return nil
            }
            return ImmShift { imm: imm16 as uint16, shift: shift as uint8 }
        }
        ARG_IMMEDIATE_OPT_LSL_AMOUNT_16_0_48 => {
            let imm16 = (x >> 5) & ((1 << 16) - 1)
            let hw = (x >> 21) & ((1 << 2) - 1)
            let shift = hw * 16
            return ImmShift { imm: imm16 as uint16, shift: shift as uint8 }
        }
        ARG_IMMEDIATE_SBFIZ_SBFM_32_M_BITFIELD_LSB_32_IMMR => {
            let immr = (x >> 16) & ((1 << 6) - 1)
            if immr > 31 {
                return nil
            }
            return Imm { imm: 32 - immr, decimal: true }
        }
        ARG_IMMEDIATE_SBFIZ_SBFM_32_M_BITFIELD_WIDTH_32_IMMS => {
            let imms = (x >> 10) & ((1 << 6) - 1)
            if imms > 31 {
                return nil
            }
            return Imm { imm: imms + 1, decimal: true }
        }
        ARG_IMMEDIATE_SBFIZ_SBFM_64_M_BITFIELD_LSB_64_IMMR => {
            let immr = (x >> 16) & ((1 << 6) - 1)
            return Imm { imm: 64 - immr, decimal: true }
        }
        ARG_IMMEDIATE_SBFIZ_SBFM_64_M_BITFIELD_WIDTH_64_IMMS => {
            let imms = (x >> 10) & ((1 << 6) - 1)
            return Imm { imm: imms + 1, decimal: true }
        }
        ARG_IMMEDIATE_SBFX_SBFM_32_M_BITFIELD_LSB_32_IMMR => {
            let immr = (x >> 16) & ((1 << 6) - 1)
            if immr > 31 {
                return nil
            }
            return Imm { imm: immr, decimal: true }
        }
        ARG_IMMEDIATE_SBFX_SBFM_32_M_BITFIELD_WIDTH_32_IMMS => {
            let immr = (x >> 16) & ((1 << 6) - 1)
            let imms = (x >> 10) & ((1 << 6) - 1)
            let width = imms - immr + 1
            if width < 1 or width > 32 - immr {
                return nil
            }
            return Imm { imm: width, decimal: true }
        }
        ARG_IMMEDIATE_SBFX_SBFM_64_M_BITFIELD_LSB_64_IMMR => {
            let immr = (x >> 16) & ((1 << 6) - 1)
            return Imm { imm: immr, decimal: true }
        }
        ARG_IMMEDIATE_SBFX_SBFM_64_M_BITFIELD_WIDTH_64_IMMS => {
            let immr = (x >> 16) & ((1 << 6) - 1)
            let imms = (x >> 10) & ((1 << 6) - 1)
            let width = imms - immr + 1
            if width < 1 or width > 64 - immr {
                return nil
            }
            return Imm { imm: width, decimal: true }
        }
        ARG_IMMEDIATE_SHIFT_32_IMPLICIT_IMM16_HW => {
            let imm16 = (x >> 5) & ((1 << 16) - 1)
            let hw = (x >> 21) & ((1 << 2) - 1)
            let shift = hw * 16
            if shift > 16 {
                return nil
            }
            let result = (imm16 as uint32) << shift
            return Imm { imm: result, decimal: false }
        }
        ARG_IMMEDIATE_SHIFT_32_IMPLICIT_INVERSE_IMM16_HW => {
            let imm16 = (x >> 5) & ((1 << 16) - 1)
            let hw = (x >> 21) & ((1 << 2) - 1)
            let shift = hw * 16
            if shift > 16 {
                return nil
            }
            let result = (imm16 as uint32) << shift
            return Imm { imm: ~result, decimal: false }
        }
        ARG_IMMEDIATE_SHIFT_64_IMPLICIT_IMM16_HW => {
            let imm16 = (x >> 5) & ((1 << 16) - 1)
            let hw = (x >> 21) & ((1 << 2) - 1)
            let shift = hw * 16
            let result = (imm16 as uint64) << shift
            return Imm64 { imm: result, decimal: false }
        }
        ARG_IMMEDIATE_SHIFT_64_IMPLICIT_INVERSE_IMM16_HW => {
            let imm16 = (x >> 5) & ((1 << 16) - 1)
            let hw = (x >> 21) & ((1 << 2) - 1)
            let shift = hw * 16
            let result = (imm16 as uint64) << shift
            return Imm64 { imm: ~result, decimal: false }
        }
        ARG_IMMEDIATE_UBFIZ_UBFM_32_M_BITFIELD_LSB_32_IMMR => {
            let immr = (x >> 16) & ((1 << 6) - 1)
            if immr > 31 {
                return nil
            }
            return Imm { imm: 32 - immr, decimal: true }
        }
        ARG_IMMEDIATE_UBFIZ_UBFM_32_M_BITFIELD_WIDTH_32_IMMS => {
            let imms = (x >> 10) & ((1 << 6) - 1)
            if imms > 31 {
                return nil
            }
            return Imm { imm: imms + 1, decimal: true }
        }
        ARG_IMMEDIATE_UBFIZ_UBFM_64_M_BITFIELD_LSB_64_IMMR => {
            let immr = (x >> 16) & ((1 << 6) - 1)
            return Imm { imm: 64 - immr, decimal: true }
        }
        ARG_IMMEDIATE_UBFIZ_UBFM_64_M_BITFIELD_WIDTH_64_IMMS => {
            let imms = (x >> 10) & ((1 << 6) - 1)
            return Imm { imm: imms + 1, decimal: true }
        }
        ARG_IMMEDIATE_UBFX_UBFM_32_M_BITFIELD_LSB_32_IMMR => {
            let immr = (x >> 16) & ((1 << 6) - 1)
            if immr > 31 {
                return nil
            }
            return Imm { imm: immr, decimal: true }
        }
        ARG_IMMEDIATE_UBFX_UBFM_32_M_BITFIELD_WIDTH_32_IMMS => {
            let immr = (x >> 16) & ((1 << 6) - 1)
            let imms = (x >> 10) & ((1 << 6) - 1)
            let width = imms - immr + 1
            if width < 1 or width > 32 - immr {
                return nil
            }
            return Imm { imm: width, decimal: true }
        }
        ARG_IMMEDIATE_UBFX_UBFM_64_M_BITFIELD_LSB_64_IMMR => {
            let immr = (x >> 16) & ((1 << 6) - 1)
            return Imm { imm: immr, decimal: true }
        }
        ARG_IMMEDIATE_UBFX_UBFM_64_M_BITFIELD_WIDTH_64_IMMS => {
            let immr = (x >> 16) & ((1 << 6) - 1)
            let imms = (x >> 10) & ((1 << 6) - 1)
            let width = imms - immr + 1
            if width < 1 or width > 64 - immr {
                return nil
            }
            return Imm { imm: width, decimal: true }
        }
        ARG_RT_31_1_W_0_X_1 => {
            let b5 = (x >> 31) & 1
            let rt = x & ((1 << 5) - 1)
            if b5 == 0 {
                return W0 + (rt as Reg)
            } else {
                return X0 + (rt as Reg)
            }
        }
        ARG_COND_ALLOW_ALNV_NORMAL => {
            let cond = (x >> 12) & ((1 << 4) - 1)
            return Cond { value: cond as uint8, invert: false }
        }
        ARG_CONDITIONAL => {
            let cond = x & ((1 << 4) - 1)
            return Cond { value: cond as uint8, invert: false }
        }
        ARG_COND_NOT_ALLOW_ALNV_INVERT => {
            let cond = (x >> 12) & ((1 << 4) - 1)
            if cond >> 1 == 7 {
                return nil
            }
            return Cond { value: cond as uint8, invert: true }
        }
        ARG_CM => {
            let c_rm = (x >> 8) & ((1 << 4) - 1)
            return c_rm as Imm_c
        }
        ARG_CN => {
            let c_rn = (x >> 12) & ((1 << 4) - 1)
            return c_rn as Imm_c
        }
        ARG_OPTION_DMB_BO_SYSTEM_C_RM => {
            let c_rm = (x >> 8) & ((1 << 4) - 1)
            return c_rm as Imm_option
        }
        ARG_OPTION_DSB_BO_SYSTEM_C_RM => {
            let c_rm = (x >> 8) & ((1 << 4) - 1)
            return c_rm as Imm_option
        }
        ARG_OPTION_ISB_BI_SYSTEM_C_RM => {
            let c_rm = (x >> 8) & ((1 << 4) - 1)
            if c_rm == 15 {
                return c_rm as Imm_option
            }
            return Imm { imm: c_rm, decimal: false }
        }
        ARG_PRFOP_RT => {
            let rt = x & ((1 << 5) - 1)
            return rt as Imm_prfop
        }
        ARG_PSTATEFIELD_OP1_OP2_SP_SEL_05_DAIF_SET_36_DAIF_CLR_37 => {
            let op1 = (x >> 16) & ((1 << 3) - 1)
            let op2 = (x >> 5) & ((1 << 3) - 1)
            if op1 == 0 and op2 == 5 {
                return SP_SEL
            } else if op1 == 3 and op2 == 6 {
                return DAIF_SET
            } else if op1 == 3 and op2 == 7 {
                return DAIF_CLR
            }
            return nil
        }
        ARG_SYSREG_O0_OP1_C_RN_C_RM_OP2 => {
            let op0 = (x >> 19) & ((1 << 2) - 1)
            let op1 = (x >> 16) & ((1 << 3) - 1)
            let c_rn = (x >> 12) & ((1 << 4) - 1)
            let c_rm = (x >> 8) & ((1 << 4) - 1)
            let op2 = (x >> 5) & ((1 << 3) - 1)
            return Systemreg { op0: op0 as uint8, op1: op1 as uint8, cn: c_rn as uint8, cm: c_rm as uint8, op2: op2 as uint8 }
        }
        ARG_SYSOP_AT_SYS_CR_SYSTEM => {
            return nil
        }
        ARG_SYSOP_SYS_CR_SYSTEM => {
            return nil
        }
        ARG_SYSOP_DC_SYS_CR_SYSTEM | ARG_SYSOP_TLBI_SYS_CR_SYSTEM => {
            let op1 = (x >> 16) & 7
            let cn = (x >> 12) & 15
            let cm = (x >> 8) & 15
            let op2 = (x >> 5) & 7
            let sys_inst = SysInstFields { op1: op1 as uint8, cn: cn as uint8, cm: cm as uint8, op2: op2 as uint8 }
            let attrs = sys_inst.get_attrs()
            let reg = (x & 31) as integer
            if not attrs.has_operand2 {
                if reg == 31 {
                    return SysOp { op: sys_inst, r: 0, has_operand2: false }
                }
                return nil
            }
            return SysOp { op: sys_inst, r: X0 + (reg as Reg), has_operand2: true }
        }
        ARG_BT => {
            return B0 + ((x & ((1 << 5) - 1)) as Reg)
        }
        ARG_DT => {
            return D0 + ((x & ((1 << 5) - 1)) as Reg)
        }
        ARG_DT2 => {
            return D0 + (((x >> 10) & ((1 << 5) - 1)) as Reg)
        }
        ARG_HT => {
            return H0 + ((x & ((1 << 5) - 1)) as Reg)
        }
        ARG_IMMEDIATE_0_63_IMMH_IMMB_U_INTIMMHIMMB64_8 => {
            let immh = (x >> 19) & ((1 << 4) - 1)
            if immh & 8 == 0 {
                return nil
            }
            let immb = (x >> 16) & ((1 << 3) - 1)
            return Imm { imm: (immh << 3) + immb - 64, decimal: true }
        }
        ARG_IMMEDIATE_0_WIDTH_IMMH_IMMB_SEE_ADVANCED_SIM_DMODIFIEDIMMEDIATE_0_U_INTIMMHIMMB8_1_U_INTIMMHIMMB16_2_U_INTIMMHIMMB32_4 => {
            let immh = (x >> 19) & ((1 << 4) - 1)
            let immb = (x >> 16) & ((1 << 3) - 1)
            if immh == 1 {
                return Imm { imm: (immh << 3) + immb - 8, decimal: true }
            } else if immh >> 1 == 1 {
                return Imm { imm: (immh << 3) + immb - 16, decimal: true }
            } else if immh >> 2 == 1 {
                return Imm { imm: (immh << 3) + immb - 32, decimal: true }
            } else {
                return nil
            }
        }
        ARG_IMMEDIATE_0_WIDTH_IMMH_IMMB_SEE_ADVANCED_SIM_DMODIFIEDIMMEDIATE_0_U_INTIMMHIMMB8_1_U_INTIMMHIMMB16_2_U_INTIMMHIMMB32_4_U_INTIMMHIMMB64_8 => {
            let immh = (x >> 19) & ((1 << 4) - 1)
            let immb = (x >> 16) & ((1 << 3) - 1)
            if immh == 1 {
                return Imm { imm: (immh << 3) + immb - 8, decimal: true }
            } else if immh >> 1 == 1 {
                return Imm { imm: (immh << 3) + immb - 16, decimal: true }
            } else if immh >> 2 == 1 {
                return Imm { imm: (immh << 3) + immb - 32, decimal: true }
            } else if immh >> 3 == 1 {
                return Imm { imm: (immh << 3) + immb - 64, decimal: true }
            } else {
                return nil
            }
        }
        ARG_IMMEDIATE_0_WIDTH_M1_IMMH_IMMB_U_INTIMMHIMMB8_1_U_INTIMMHIMMB16_2_U_INTIMMHIMMB32_4_U_INTIMMHIMMB64_8 => {
            let immh = (x >> 19) & ((1 << 4) - 1)
            let immb = (x >> 16) & ((1 << 3) - 1)
            if immh == 1 {
                return Imm { imm: (immh << 3) + immb - 8, decimal: true }
            } else if immh >> 1 == 1 {
                return Imm { imm: (immh << 3) + immb - 16, decimal: true }
            } else if immh >> 2 == 1 {
                return Imm { imm: (immh << 3) + immb - 32, decimal: true }
            } else if immh >> 3 == 1 {
                return Imm { imm: (immh << 3) + immb - 64, decimal: true }
            } else {
                return nil
            }
        }
        ARG_IMMEDIATE_0_WIDTH_SIZE_8_0_16_1_32_2 => {
            let size = (x >> 22) & ((1 << 2) - 1)
            when size is {
                0 => {
                    return Imm { imm: 8, decimal: true }
                }
                1 => {
                    return Imm { imm: 16, decimal: true }
                }
                2 => {
                    return Imm { imm: 32, decimal: true }
                }
                _ => {
                    return nil
                }
            }
        }
        ARG_IMMEDIATE_1_64_IMMH_IMMB_128_U_INTIMMHIMMB_8 => {
            let immh = (x >> 19) & ((1 << 4) - 1)
            if immh & 8 == 0 {
                return nil
            }
            let immb = (x >> 16) & ((1 << 3) - 1)
            return Imm { imm: 128 - ((immh << 3) + immb), decimal: true }
        }
        ARG_IMMEDIATE_1_WIDTH_IMMH_IMMB_16_U_INTIMMHIMMB_1_32_U_INTIMMHIMMB_2_64_U_INTIMMHIMMB_4 => {
            let immh = (x >> 19) & ((1 << 4) - 1)
            let immb = (x >> 16) & ((1 << 3) - 1)
            if immh == 1 {
                return Imm { imm: 16 - ((immh << 3) + immb), decimal: true }
            } else if immh >> 1 == 1 {
                return Imm { imm: 32 - ((immh << 3) + immb), decimal: true }
            } else if immh >> 2 == 1 {
                return Imm { imm: 64 - ((immh << 3) + immb), decimal: true }
            } else {
                return nil
            }
        }
        ARG_IMMEDIATE_1_WIDTH_IMMH_IMMB_SEE_ADVANCED_SIM_DMODIFIEDIMMEDIATE_0_16_U_INTIMMHIMMB_1_32_U_INTIMMHIMMB_2_64_U_INTIMMHIMMB_4 => {
            let immh = (x >> 19) & ((1 << 4) - 1)
            let immb = (x >> 16) & ((1 << 3) - 1)
            if immh == 1 {
                return Imm { imm: 16 - ((immh << 3) + immb), decimal: true }
            } else if immh >> 1 == 1 {
                return Imm { imm: 32 - ((immh << 3) + immb), decimal: true }
            } else if immh >> 2 == 1 {
                return Imm { imm: 64 - ((immh << 3) + immb), decimal: true }
            } else {
                return nil
            }
        }
        ARG_IMMEDIATE_1_WIDTH_IMMH_IMMB_SEE_ADVANCED_SIM_DMODIFIEDIMMEDIATE_0_16_U_INTIMMHIMMB_1_32_U_INTIMMHIMMB_2_64_U_INTIMMHIMMB_4_128_U_INTIMMHIMMB_8 => {
            let immh = (x >> 19) & ((1 << 4) - 1)
            let immb = (x >> 16) & ((1 << 3) - 1)
            if immh == 1 {
                return Imm { imm: 16 - ((immh << 3) + immb), decimal: true }
            } else if immh >> 1 == 1 {
                return Imm { imm: 32 - ((immh << 3) + immb), decimal: true }
            } else if immh >> 2 == 1 {
                return Imm { imm: 64 - ((immh << 3) + immb), decimal: true }
            } else if immh >> 3 == 1 {
                return Imm { imm: 128 - ((immh << 3) + immb), decimal: true }
            } else {
                return nil
            }
        }
        ARG_IMMEDIATE_8X8_A_B_C_D_E_F_G_H => {
            let mutable imm: uint64 = 0
            if x & (1 << 5) != 0 {
                imm = (1 << 8) - 1
            } else {
                imm = 0
            }
            if x & (1 << 6) != 0 {
                imm += ((1 << 8) - 1) << 8
            }
            if x & (1 << 7) != 0 {
                imm += ((1 << 8) - 1) << 16
            }
            if x & (1 << 8) != 0 {
                imm += ((1 << 8) - 1) << 24
            }
            if x & (1 << 9) != 0 {
                imm += ((1 << 8) - 1) << 32
            }
            if x & (1 << 16) != 0 {
                imm += ((1 << 8) - 1) << 40
            }
            if x & (1 << 17) != 0 {
                imm += ((1 << 8) - 1) << 48
            }
            if x & (1 << 18) != 0 {
                imm += ((1 << 8) - 1) << 56
            }
            return Imm64 { imm: imm, decimal: false }
        }
        ARG_IMMEDIATE_EXP_3_PRE_4_A_B_C_D_E_F_G_H => {
            let pre = (x >> 5) & ((1 << 4) - 1)
            let mutable exp = 1 - ((x >> 17) & 1)
            exp = (exp << 2) + (((x >> 16) & 1) << 1) + ((x >> 9) & 1)
            let s = (x >> 18) & 1
            return Imm_fp { s: s as uint8, exp: (exp as int8) - 3, pre: pre as uint8 }
        }
        ARG_IMMEDIATE_EXP_3_PRE_4_IMM8 => {
            let pre = (x >> 13) & ((1 << 4) - 1)
            let mutable exp = 1 - ((x >> 19) & 1)
            exp = (exp << 2) + ((x >> 17) & ((1 << 2) - 1))
            let s = (x >> 20) & 1
            return Imm_fp { s: s as uint8, exp: (exp as int8) - 3, pre: pre as uint8 }
        }
        ARG_IMMEDIATE_FBITS_MIN_1_MAX_0_SUB_0_IMMH_IMMB_64_U_INTIMMHIMMB_4_128_U_INTIMMHIMMB_8 => {
            let immh = (x >> 19) & ((1 << 4) - 1)
            let immb = (x >> 16) & ((1 << 3) - 1)
            if immh >> 2 == 1 {
                return Imm { imm: 64 - ((immh << 3) + immb), decimal: true }
            } else if immh >> 3 == 1 {
                return Imm { imm: 128 - ((immh << 3) + immb), decimal: true }
            } else {
                return nil
            }
        }
        ARG_IMMEDIATE_FBITS_MIN_1_MAX_0_SUB_0_IMMH_IMMB_SEE_ADVANCED_SIM_DMODIFIEDIMMEDIATE_0_64_U_INTIMMHIMMB_4_128_U_INTIMMHIMMB_8 => {
            let immh = (x >> 19) & ((1 << 4) - 1)
            let immb = (x >> 16) & ((1 << 3) - 1)
            if immh >> 2 == 1 {
                return Imm { imm: 64 - ((immh << 3) + immb), decimal: true }
            } else if immh >> 3 == 1 {
                return Imm { imm: 128 - ((immh << 3) + immb), decimal: true }
            } else {
                return nil
            }
        }
        ARG_IMMEDIATE_FBITS_MIN_1_MAX_32_SUB_64_SCALE => {
            let scale = (x >> 10) & ((1 << 6) - 1)
            let fbits = 64 - scale
            if fbits > 32 {
                return nil
            }
            return Imm { imm: fbits, decimal: true }
        }
        ARG_IMMEDIATE_FBITS_MIN_1_MAX_64_SUB_64_SCALE => {
            let scale = (x >> 10) & ((1 << 6) - 1)
            let fbits = 64 - scale
            return Imm { imm: fbits, decimal: true }
        }
        ARG_IMMEDIATE_FLOATZERO => {
            return Imm { imm: 0, decimal: true }
        }
        ARG_IMMEDIATE_INDEX_Q_IMM4_IMM4LT20GT_00_IMM4_10 => {
            let q = (x >> 30) & 1
            let imm4 = (x >> 11) & ((1 << 4) - 1)
            if q == 1 or imm4 >> 3 == 0 {
                return Imm { imm: imm4, decimal: true }
            } else {
                return nil
            }
        }
        ARG_IMMEDIATE_MSL_A_B_C_D_E_F_G_H_CMODE_8_0_16_1 => {
            let mutable shift: uint8 = 0
            let mutable imm8 = (x >> 16) & ((1 << 3) - 1)
            imm8 = (imm8 << 5) | ((x >> 5) & ((1 << 5) - 1))
            if (x >> 12) & 1 == 0 {
                shift = 8 + 128
            } else {
                shift = 16 + 128
            }
            return ImmShift { imm: imm8 as uint16, shift: shift }
        }
        ARG_IMMEDIATE_OPT_LSL_A_B_C_D_E_F_G_H_CMODE_0_0_8_1 => {
            let mutable imm8 = (x >> 16) & ((1 << 3) - 1)
            imm8 = (imm8 << 5) | ((x >> 5) & ((1 << 5) - 1))
            let cmode1 = (x >> 13) & 1
            let shift = 8 * cmode1
            return ImmShift { imm: imm8 as uint16, shift: shift as uint8 }
        }
        ARG_IMMEDIATE_OPT_LSL_A_B_C_D_E_F_G_H_CMODE_0_0_8_1_16_2_24_3 => {
            let mutable imm8 = (x >> 16) & ((1 << 3) - 1)
            imm8 = (imm8 << 5) | ((x >> 5) & ((1 << 5) - 1))
            let cmode1 = (x >> 13) & ((1 << 2) - 1)
            let shift = 8 * cmode1
            return ImmShift { imm: imm8 as uint16, shift: shift as uint8 }
        }
        ARG_IMMEDIATE_OPT_LSL_ZERO_A_B_C_D_E_F_G_H => {
            let mutable imm8 = (x >> 16) & ((1 << 3) - 1)
            imm8 = (imm8 << 5) | ((x >> 5) & ((1 << 5) - 1))
            return ImmShift { imm: imm8 as uint16, shift: 0 }
        }
        ARG_IMMEDIATE_ZERO => {
            return Imm { imm: 0, decimal: true }
        }
        ARG_QD => {
            return Q0 + ((x & ((1 << 5) - 1)) as Reg)
        }
        ARG_QN => {
            return Q0 + (((x >> 5) & ((1 << 5) - 1)) as Reg)
        }
        ARG_QT => {
            return Q0 + ((x & ((1 << 5) - 1)) as Reg)
        }
        ARG_QT2 => {
            return Q0 + (((x >> 10) & ((1 << 5) - 1)) as Reg)
        }
        ARG_RN_16_5_W_1_W_2_W_4_X_8 => {
            let imm5 = (x >> 16) & ((1 << 5) - 1)
            if imm5 & 1 == 1 or imm5 & 2 == 2 or imm5 & 4 == 4 {
                return W0 + (((x >> 5) & ((1 << 5) - 1)) as Reg)
            } else if imm5 & 8 == 8 {
                return X0 + (((x >> 5) & ((1 << 5) - 1)) as Reg)
            } else {
                return nil
            }
        }
        ARG_ST => {
            return S0 + ((x & ((1 << 5) - 1)) as Reg)
        }
        ARG_ST2 => {
            return S0 + (((x >> 10) & ((1 << 5) - 1)) as Reg)
        }
        ARG_VD_16_5_B_1_H_2_S_4_D_8 => {
            let imm5 = (x >> 16) & ((1 << 5) - 1)
            let rd = x & ((1 << 5) - 1)
            if imm5 & 1 == 1 {
                return B0 + (rd as Reg)
            } else if imm5 & 2 == 2 {
                return H0 + (rd as Reg)
            } else if imm5 & 4 == 4 {
                return S0 + (rd as Reg)
            } else if imm5 & 8 == 8 {
                return D0 + (rd as Reg)
            } else {
                return nil
            }
        }
        ARG_VD_19_4_B_1_H_2_S_4 => {
            let immh = (x >> 19) & ((1 << 4) - 1)
            let rd = x & ((1 << 5) - 1)
            if immh == 1 {
                return B0 + (rd as Reg)
            } else if immh >> 1 == 1 {
                return H0 + (rd as Reg)
            } else if immh >> 2 == 1 {
                return S0 + (rd as Reg)
            } else {
                return nil
            }
        }
        ARG_VD_19_4_B_1_H_2_S_4_D_8 => {
            let immh = (x >> 19) & ((1 << 4) - 1)
            let rd = x & ((1 << 5) - 1)
            if immh == 1 {
                return B0 + (rd as Reg)
            } else if immh >> 1 == 1 {
                return H0 + (rd as Reg)
            } else if immh >> 2 == 1 {
                return S0 + (rd as Reg)
            } else if immh >> 3 == 1 {
                return D0 + (rd as Reg)
            } else {
                return nil
            }
        }
        ARG_VD_19_4_D_8 => {
            let immh = (x >> 19) & ((1 << 4) - 1)
            let rd = x & ((1 << 5) - 1)
            if immh >> 3 == 1 {
                return D0 + (rd as Reg)
            } else {
                return nil
            }
        }
        ARG_VD_19_4_S_4_D_8 => {
            let immh = (x >> 19) & ((1 << 4) - 1)
            let rd = x & ((1 << 5) - 1)
            if immh >> 2 == 1 {
                return S0 + (rd as Reg)
            } else if immh >> 3 == 1 {
                return D0 + (rd as Reg)
            } else {
                return nil
            }
        }
        ARG_VD_22_1_S_0 => {
            let sz = (x >> 22) & 1
            let rd = x & ((1 << 5) - 1)
            if sz == 0 {
                return S0 + (rd as Reg)
            } else {
                return nil
            }
        }
        ARG_VD_22_1_S_0_D_1 => {
            let sz = (x >> 22) & 1
            let rd = x & ((1 << 5) - 1)
            if sz == 0 {
                return S0 + (rd as Reg)
            } else {
                return D0 + (rd as Reg)
            }
        }
        ARG_VD_22_1_S_1 => {
            let sz = (x >> 22) & 1
            let rd = x & ((1 << 5) - 1)
            if sz == 1 {
                return S0 + (rd as Reg)
            } else {
                return nil
            }
        }
        ARG_VD_22_2_B_0_H_1_S_2 => {
            let size = (x >> 22) & ((1 << 2) - 1)
            let rd = x & ((1 << 5) - 1)
            if size == 0 {
                return B0 + (rd as Reg)
            } else if size == 1 {
                return H0 + (rd as Reg)
            } else if size == 2 {
                return S0 + (rd as Reg)
            } else {
                return nil
            }
        }
        ARG_VD_22_2_B_0_H_1_S_2_D_3 => {
            let size = (x >> 22) & ((1 << 2) - 1)
            let rd = x & ((1 << 5) - 1)
            if size == 0 {
                return B0 + (rd as Reg)
            } else if size == 1 {
                return H0 + (rd as Reg)
            } else if size == 2 {
                return S0 + (rd as Reg)
            } else {
                return D0 + (rd as Reg)
            }
        }
        ARG_VD_22_2_D_3 => {
            let size = (x >> 22) & ((1 << 2) - 1)
            let rd = x & ((1 << 5) - 1)
            if size == 3 {
                return D0 + (rd as Reg)
            } else {
                return nil
            }
        }
        ARG_VD_22_2_H_0_S_1_D_2 => {
            let size = (x >> 22) & ((1 << 2) - 1)
            let rd = x & ((1 << 5) - 1)
            if size == 0 {
                return H0 + (rd as Reg)
            } else if size == 1 {
                return S0 + (rd as Reg)
            } else if size == 2 {
                return D0 + (rd as Reg)
            } else {
                return nil
            }
        }
        ARG_VD_22_2_H_1_S_2 => {
            let size = (x >> 22) & ((1 << 2) - 1)
            let rd = x & ((1 << 5) - 1)
            if size == 1 {
                return H0 + (rd as Reg)
            } else if size == 2 {
                return S0 + (rd as Reg)
            } else {
                return nil
            }
        }
        ARG_VD_22_2_S_1_D_2 => {
            let size = (x >> 22) & ((1 << 2) - 1)
            let rd = x & ((1 << 5) - 1)
            if size == 1 {
                return S0 + (rd as Reg)
            } else if size == 2 {
                return D0 + (rd as Reg)
            } else {
                return nil
            }
        }
        ARG_VD_ARRANGEMENT_16_B => {
            let rd = x & ((1 << 5) - 1)
            return RegisterWithArrangement { r: V0 + (rd as Reg), a: ARRANGEMENT16_B, cnt: 0 }
        }
        ARG_VD_ARRANGEMENT_2_D => {
            let rd = x & ((1 << 5) - 1)
            return RegisterWithArrangement { r: V0 + (rd as Reg), a: ARRANGEMENT2_D, cnt: 0 }
        }
        ARG_VD_ARRANGEMENT_4_S => {
            let rd = x & ((1 << 5) - 1)
            return RegisterWithArrangement { r: V0 + (rd as Reg), a: ARRANGEMENT4_S, cnt: 0 }
        }
        ARG_VD_ARRANGEMENT_D_INDEX_1 => {
            let rd = x & ((1 << 5) - 1)
            return RegisterWithArrangementAndIndex { r: V0 + (rd as Reg), a: ARRANGEMENT_D, index: 1, cnt: 0 }
        }
        ARG_VD_ARRANGEMENT_IMM5_B_1_H_2_S_4_D_8_INDEX_IMM5_IMM5LT41GT_1_IMM5LT42GT_2_IMM5LT43GT_4_IMM5LT4GT_8_1 => {
            let mutable a: Arrangement = 0
            let mutable index: uint32 = 0
            let rd = x & ((1 << 5) - 1)
            let imm5 = (x >> 16) & ((1 << 5) - 1)
            if imm5 & 1 == 1 {
                a = ARRANGEMENT_B
                index = imm5 >> 1
            } else if imm5 & 2 == 2 {
                a = ARRANGEMENT_H
                index = imm5 >> 2
            } else if imm5 & 4 == 4 {
                a = ARRANGEMENT_S
                index = imm5 >> 3
            } else if imm5 & 8 == 8 {
                a = ARRANGEMENT_D
                index = imm5 >> 4
            } else {
                return nil
            }
            return RegisterWithArrangementAndIndex { r: V0 + (rd as Reg), a: a, index: index as uint8, cnt: 0 }
        }
        ARG_VD_ARRANGEMENT_IMM5_Q_8_B_10_16_B_11_4_H_20_8_H_21_2_S_40_4_S_41_2_D_81 => {
            let rd = x & ((1 << 5) - 1)
            let imm5 = (x >> 16) & ((1 << 5) - 1)
            let q = (x >> 30) & 1
            if imm5 & 1 == 1 {
                if q == 0 {
                    return RegisterWithArrangement { r: V0 + (rd as Reg), a: ARRANGEMENT8_B, cnt: 0 }
                } else {
                    return RegisterWithArrangement { r: V0 + (rd as Reg), a: ARRANGEMENT16_B, cnt: 0 }
                }
            } else if imm5 & 2 == 2 {
                if q == 0 {
                    return RegisterWithArrangement { r: V0 + (rd as Reg), a: ARRANGEMENT4_H, cnt: 0 }
                } else {
                    return RegisterWithArrangement { r: V0 + (rd as Reg), a: ARRANGEMENT8_H, cnt: 0 }
                }
            } else if imm5 & 4 == 4 {
                if q == 0 {
                    return RegisterWithArrangement { r: V0 + (rd as Reg), a: ARRANGEMENT2_S, cnt: 0 }
                } else {
                    return RegisterWithArrangement { r: V0 + (rd as Reg), a: ARRANGEMENT4_S, cnt: 0 }
                }
            } else if imm5 & 8 == 8 and q == 1 {
                return RegisterWithArrangement { r: V0 + (rd as Reg), a: ARRANGEMENT2_D, cnt: 0 }
            } else {
                return nil
            }
        }
        ARG_VD_ARRANGEMENT_IMMH_Q_SEE_ADVANCED_SIM_DMODIFIEDIMMEDIATE_00_2_S_40_4_S_41_2_D_81 => {
            let rd = x & ((1 << 5) - 1)
            let immh = (x >> 19) & ((1 << 4) - 1)
            let q = (x >> 30) & 1
            if immh >> 2 == 1 {
                if q == 0 {
                    return RegisterWithArrangement { r: V0 + (rd as Reg), a: ARRANGEMENT2_S, cnt: 0 }
                } else {
                    return RegisterWithArrangement { r: V0 + (rd as Reg), a: ARRANGEMENT4_S, cnt: 0 }
                }
            } else if immh >> 3 == 1 {
                if q == 1 {
                    return RegisterWithArrangement { r: V0 + (rd as Reg), a: ARRANGEMENT2_D, cnt: 0 }
                }
            }
            return nil
        }
        ARG_VD_ARRANGEMENT_IMMH_Q_SEE_ADVANCED_SIM_DMODIFIEDIMMEDIATE_00_8_B_10_16_B_11_4_H_20_8_H_21_2_S_40_4_S_41 => {
            let rd = x & ((1 << 5) - 1)
            let immh = (x >> 19) & ((1 << 4) - 1)
            let q = (x >> 30) & 1
            if immh == 1 {
                if q == 0 {
                    return RegisterWithArrangement { r: V0 + (rd as Reg), a: ARRANGEMENT8_B, cnt: 0 }
                } else {
                    return RegisterWithArrangement { r: V0 + (rd as Reg), a: ARRANGEMENT16_B, cnt: 0 }
                }
            } else if immh >> 1 == 1 {
                if q == 0 {
                    return RegisterWithArrangement { r: V0 + (rd as Reg), a: ARRANGEMENT4_H, cnt: 0 }
                } else {
                    return RegisterWithArrangement { r: V0 + (rd as Reg), a: ARRANGEMENT8_H, cnt: 0 }
                }
            } else if immh >> 2 == 1 {
                if q == 0 {
                    return RegisterWithArrangement { r: V0 + (rd as Reg), a: ARRANGEMENT2_S, cnt: 0 }
                } else {
                    return RegisterWithArrangement { r: V0 + (rd as Reg), a: ARRANGEMENT4_S, cnt: 0 }
                }
            }
            return nil
        }
        ARG_VD_ARRANGEMENT_IMMH_Q_SEE_ADVANCED_SIM_DMODIFIEDIMMEDIATE_00_8_B_10_16_B_11_4_H_20_8_H_21_2_S_40_4_S_41_2_D_81 => {
            let rd = x & ((1 << 5) - 1)
            let immh = (x >> 19) & ((1 << 4) - 1)
            let q = (x >> 30) & 1
            if immh == 1 {
                if q == 0 {
                    return RegisterWithArrangement { r: V0 + (rd as Reg), a: ARRANGEMENT8_B, cnt: 0 }
                } else {
                    return RegisterWithArrangement { r: V0 + (rd as Reg), a: ARRANGEMENT16_B, cnt: 0 }
                }
            } else if immh >> 1 == 1 {
                if q == 0 {
                    return RegisterWithArrangement { r: V0 + (rd as Reg), a: ARRANGEMENT4_H, cnt: 0 }
                } else {
                    return RegisterWithArrangement { r: V0 + (rd as Reg), a: ARRANGEMENT8_H, cnt: 0 }
                }
            } else if immh >> 2 == 1 {
                if q == 0 {
                    return RegisterWithArrangement { r: V0 + (rd as Reg), a: ARRANGEMENT2_S, cnt: 0 }
                } else {
                    return RegisterWithArrangement { r: V0 + (rd as Reg), a: ARRANGEMENT4_S, cnt: 0 }
                }
            } else if immh >> 3 == 1 {
                if q == 1 {
                    return RegisterWithArrangement { r: V0 + (rd as Reg), a: ARRANGEMENT2_D, cnt: 0 }
                }
            }
            return nil
        }
        ARG_VD_ARRANGEMENT_IMMH_SEE_ADVANCED_SIM_DMODIFIEDIMMEDIATE_0_8_H_1_4_S_2_2_D_4 => {
            let rd = x & ((1 << 5) - 1)
            let immh = (x >> 19) & ((1 << 4) - 1)
            if immh == 1 {
                return RegisterWithArrangement { r: V0 + (rd as Reg), a: ARRANGEMENT8_H, cnt: 0 }
            } else if immh >> 1 == 1 {
                return RegisterWithArrangement { r: V0 + (rd as Reg), a: ARRANGEMENT4_S, cnt: 0 }
            } else if immh >> 2 == 1 {
                return RegisterWithArrangement { r: V0 + (rd as Reg), a: ARRANGEMENT2_D, cnt: 0 }
            }
            return nil
        }
        ARG_VD_ARRANGEMENT_Q_2_S_0_4_S_1 => {
            let rd = x & ((1 << 5) - 1)
            let q = (x >> 30) & 1
            if q == 0 {
                return RegisterWithArrangement { r: V0 + (rd as Reg), a: ARRANGEMENT2_S, cnt: 0 }
            } else {
                return RegisterWithArrangement { r: V0 + (rd as Reg), a: ARRANGEMENT4_S, cnt: 0 }
            }
        }
        ARG_VD_ARRANGEMENT_Q_4_H_0_8_H_1 => {
            let rd = x & ((1 << 5) - 1)
            let q = (x >> 30) & 1
            if q == 0 {
                return RegisterWithArrangement { r: V0 + (rd as Reg), a: ARRANGEMENT4_H, cnt: 0 }
            } else {
                return RegisterWithArrangement { r: V0 + (rd as Reg), a: ARRANGEMENT8_H, cnt: 0 }
            }
        }
        ARG_VD_ARRANGEMENT_Q_8_B_0_16_B_1 => {
            let rd = x & ((1 << 5) - 1)
            let q = (x >> 30) & 1
            if q == 0 {
                return RegisterWithArrangement { r: V0 + (rd as Reg), a: ARRANGEMENT8_B, cnt: 0 }
            } else {
                return RegisterWithArrangement { r: V0 + (rd as Reg), a: ARRANGEMENT16_B, cnt: 0 }
            }
        }
        ARG_VD_ARRANGEMENT_Q_SZ_2_S_00_4_S_10_2_D_11 => {
            let rd = x & ((1 << 5) - 1)
            let q = (x >> 30) & 1
            let sz = (x >> 22) & 1
            if sz == 0 and q == 0 {
                return RegisterWithArrangement { r: V0 + (rd as Reg), a: ARRANGEMENT2_S, cnt: 0 }
            } else if sz == 0 and q == 1 {
                return RegisterWithArrangement { r: V0 + (rd as Reg), a: ARRANGEMENT4_S, cnt: 0 }
            } else if sz == 1 and q == 1 {
                return RegisterWithArrangement { r: V0 + (rd as Reg), a: ARRANGEMENT2_D, cnt: 0 }
            }
            return nil
        }
        ARG_VD_ARRANGEMENT_SIZE_4_S_1_2_D_2 => {
            let rd = x & ((1 << 5) - 1)
            let size = (x >> 22) & 3
            if size == 1 {
                return RegisterWithArrangement { r: V0 + (rd as Reg), a: ARRANGEMENT4_S, cnt: 0 }
            } else if size == 2 {
                return RegisterWithArrangement { r: V0 + (rd as Reg), a: ARRANGEMENT2_D, cnt: 0 }
            }
            return nil
        }
        ARG_VD_ARRANGEMENT_SIZE_8_H_0_1_Q_3 => {
            let rd = x & ((1 << 5) - 1)
            let size = (x >> 22) & 3
            if size == 0 {
                return RegisterWithArrangement { r: V0 + (rd as Reg), a: ARRANGEMENT8_H, cnt: 0 }
            } else if size == 3 {
                return RegisterWithArrangement { r: V0 + (rd as Reg), a: ARRANGEMENT1_Q, cnt: 0 }
            }
            return nil
        }
        ARG_VD_ARRANGEMENT_SIZE_8_H_0_4_S_1_2_D_2 => {
            let rd = x & ((1 << 5) - 1)
            let size = (x >> 22) & 3
            if size == 0 {
                return RegisterWithArrangement { r: V0 + (rd as Reg), a: ARRANGEMENT8_H, cnt: 0 }
            } else if size == 1 {
                return RegisterWithArrangement { r: V0 + (rd as Reg), a: ARRANGEMENT4_S, cnt: 0 }
            } else if size == 2 {
                return RegisterWithArrangement { r: V0 + (rd as Reg), a: ARRANGEMENT2_D, cnt: 0 }
            }
            return nil
        }
        ARG_VD_ARRANGEMENT_SIZE_Q_4_H_00_8_H_01_2_S_10_4_S_11_1_D_20_2_D_21 => {
            let rd = x & ((1 << 5) - 1)
            let size = (x >> 22) & 3
            let q = (x >> 30) & 1
            if size == 0 and q == 0 {
                return RegisterWithArrangement { r: V0 + (rd as Reg), a: ARRANGEMENT4_H, cnt: 0 }
            } else if size == 0 and q == 1 {
                return RegisterWithArrangement { r: V0 + (rd as Reg), a: ARRANGEMENT8_H, cnt: 0 }
            } else if size == 1 and q == 0 {
                return RegisterWithArrangement { r: V0 + (rd as Reg), a: ARRANGEMENT2_S, cnt: 0 }
            } else if size == 1 and q == 1 {
                return RegisterWithArrangement { r: V0 + (rd as Reg), a: ARRANGEMENT4_S, cnt: 0 }
            } else if size == 2 and q == 0 {
                return RegisterWithArrangement { r: V0 + (rd as Reg), a: ARRANGEMENT1_D, cnt: 0 }
            } else if size == 2 and q == 1 {
                return RegisterWithArrangement { r: V0 + (rd as Reg), a: ARRANGEMENT2_D, cnt: 0 }
            }
            return nil
        }
        ARG_VD_ARRANGEMENT_SIZE_Q_4_H_10_8_H_11_2_S_20_4_S_21 => {
            let rd = x & ((1 << 5) - 1)
            let size = (x >> 22) & 3
            let q = (x >> 30) & 1
            if size == 1 and q == 0 {
                return RegisterWithArrangement { r: V0 + (rd as Reg), a: ARRANGEMENT4_H, cnt: 0 }
            } else if size == 1 and q == 1 {
                return RegisterWithArrangement { r: V0 + (rd as Reg), a: ARRANGEMENT8_H, cnt: 0 }
            } else if size == 2 and q == 0 {
                return RegisterWithArrangement { r: V0 + (rd as Reg), a: ARRANGEMENT2_S, cnt: 0 }
            } else if size == 2 and q == 1 {
                return RegisterWithArrangement { r: V0 + (rd as Reg), a: ARRANGEMENT4_S, cnt: 0 }
            }
            return nil
        }
        ARG_VD_ARRANGEMENT_SIZE_Q_8_B_00_16_B_01 => {
            let rd = x & ((1 << 5) - 1)
            let size = (x >> 22) & 3
            let q = (x >> 30) & 1
            if size == 0 and q == 0 {
                return RegisterWithArrangement { r: V0 + (rd as Reg), a: ARRANGEMENT8_B, cnt: 0 }
            } else if size == 0 and q == 1 {
                return RegisterWithArrangement { r: V0 + (rd as Reg), a: ARRANGEMENT16_B, cnt: 0 }
            }
            return nil
        }
        ARG_VD_ARRANGEMENT_SIZE_Q_8_B_00_16_B_01_4_H_10_8_H_11 => {
            let rd = x & ((1 << 5) - 1)
            let size = (x >> 22) & 3
            let q = (x >> 30) & 1
            if size == 0 and q == 0 {
                return RegisterWithArrangement { r: V0 + (rd as Reg), a: ARRANGEMENT8_B, cnt: 0 }
            } else if size == 0 and q == 1 {
                return RegisterWithArrangement { r: V0 + (rd as Reg), a: ARRANGEMENT16_B, cnt: 0 }
            } else if size == 1 and q == 0 {
                return RegisterWithArrangement { r: V0 + (rd as Reg), a: ARRANGEMENT4_H, cnt: 0 }
            } else if size == 1 and q == 1 {
                return RegisterWithArrangement { r: V0 + (rd as Reg), a: ARRANGEMENT8_H, cnt: 0 }
            }
            return nil
        }
        ARG_VD_ARRANGEMENT_SIZE_Q_8_B_00_16_B_01_4_H_10_8_H_11_2_S_20_4_S_21 => {
            let rd = x & ((1 << 5) - 1)
            let size = (x >> 22) & 3
            let q = (x >> 30) & 1
            if size == 0 and q == 0 {
                return RegisterWithArrangement { r: V0 + (rd as Reg), a: ARRANGEMENT8_B, cnt: 0 }
            } else if size == 0 and q == 1 {
                return RegisterWithArrangement { r: V0 + (rd as Reg), a: ARRANGEMENT16_B, cnt: 0 }
            } else if size == 1 and q == 0 {
                return RegisterWithArrangement { r: V0 + (rd as Reg), a: ARRANGEMENT4_H, cnt: 0 }
            } else if size == 1 and q == 1 {
                return RegisterWithArrangement { r: V0 + (rd as Reg), a: ARRANGEMENT8_H, cnt: 0 }
            } else if size == 2 and q == 0 {
                return RegisterWithArrangement { r: V0 + (rd as Reg), a: ARRANGEMENT2_S, cnt: 0 }
            } else if size == 2 and q == 1 {
                return RegisterWithArrangement { r: V0 + (rd as Reg), a: ARRANGEMENT4_S, cnt: 0 }
            }
            return nil
        }
        ARG_VD_ARRANGEMENT_SIZE_Q_8_B_00_16_B_01_4_H_10_8_H_11_2_S_20_4_S_21_2_D_31 => {
            let rd = x & ((1 << 5) - 1)
            let size = (x >> 22) & 3
            let q = (x >> 30) & 1
            if size == 0 and q == 0 {
                return RegisterWithArrangement { r: V0 + (rd as Reg), a: ARRANGEMENT8_B, cnt: 0 }
            } else if size == 0 and q == 1 {
                return RegisterWithArrangement { r: V0 + (rd as Reg), a: ARRANGEMENT16_B, cnt: 0 }
            } else if size == 1 and q == 0 {
                return RegisterWithArrangement { r: V0 + (rd as Reg), a: ARRANGEMENT4_H, cnt: 0 }
            } else if size == 1 and q == 1 {
                return RegisterWithArrangement { r: V0 + (rd as Reg), a: ARRANGEMENT8_H, cnt: 0 }
            } else if size == 2 and q == 0 {
                return RegisterWithArrangement { r: V0 + (rd as Reg), a: ARRANGEMENT2_S, cnt: 0 }
            } else if size == 2 and q == 1 {
                return RegisterWithArrangement { r: V0 + (rd as Reg), a: ARRANGEMENT4_S, cnt: 0 }
            } else if size == 3 and q == 1 {
                return RegisterWithArrangement { r: V0 + (rd as Reg), a: ARRANGEMENT2_D, cnt: 0 }
            }
            return nil
        }
        ARG_VD_ARRANGEMENT_SZ_4_S_0_2_D_1 => {
            let rd = x & ((1 << 5) - 1)
            let sz = (x >> 22) & 1
            if sz == 0 {
                return RegisterWithArrangement { r: V0 + (rd as Reg), a: ARRANGEMENT4_S, cnt: 0 }
            } else {
                return RegisterWithArrangement { r: V0 + (rd as Reg), a: ARRANGEMENT2_D, cnt: 0 }
            }
        }
        ARG_VD_ARRANGEMENT_SZ_Q_2_S_00_4_S_01 => {
            let rd = x & ((1 << 5) - 1)
            let sz = (x >> 22) & 1
            let q = (x >> 30) & 1
            if sz == 0 and q == 0 {
                return RegisterWithArrangement { r: V0 + (rd as Reg), a: ARRANGEMENT2_S, cnt: 0 }
            } else if sz == 0 and q == 1 {
                return RegisterWithArrangement { r: V0 + (rd as Reg), a: ARRANGEMENT4_S, cnt: 0 }
            }
            return nil
        }
        ARG_VD_ARRANGEMENT_SZ_Q_2_S_00_4_S_01_2_D_11 => {
            let rd = x & ((1 << 5) - 1)
            let sz = (x >> 22) & 1
            let q = (x >> 30) & 1
            if sz == 0 and q == 0 {
                return RegisterWithArrangement { r: V0 + (rd as Reg), a: ARRANGEMENT2_S, cnt: 0 }
            } else if sz == 0 and q == 1 {
                return RegisterWithArrangement { r: V0 + (rd as Reg), a: ARRANGEMENT4_S, cnt: 0 }
            } else if sz == 1 and q == 1 {
                return RegisterWithArrangement { r: V0 + (rd as Reg), a: ARRANGEMENT2_D, cnt: 0 }
            }
            return nil
        }
        ARG_VD_ARRANGEMENT_SZ_Q_2_S_10_4_S_11 => {
            let rd = x & ((1 << 5) - 1)
            let sz = (x >> 22) & 1
            let q = (x >> 30) & 1
            if sz == 1 and q == 0 {
                return RegisterWithArrangement { r: V0 + (rd as Reg), a: ARRANGEMENT2_S, cnt: 0 }
            } else if sz == 1 and q == 1 {
                return RegisterWithArrangement { r: V0 + (rd as Reg), a: ARRANGEMENT4_S, cnt: 0 }
            }
            return nil
        }
        ARG_VD_ARRANGEMENT_SZ_Q_4_H_00_8_H_01_2_S_10_4_S_11 => {
            let rd = x & ((1 << 5) - 1)
            let sz = (x >> 22) & 1
            let q = (x >> 30) & 1
            if sz == 0 and q == 0 {
                return RegisterWithArrangement { r: V0 + (rd as Reg), a: ARRANGEMENT4_H, cnt: 0 }
            } else if sz == 0 and q == 1 {
                return RegisterWithArrangement { r: V0 + (rd as Reg), a: ARRANGEMENT8_H, cnt: 0 }
            } else if sz == 1 and q == 0 {
                return RegisterWithArrangement { r: V0 + (rd as Reg), a: ARRANGEMENT2_S, cnt: 0 }
            } else {
                return RegisterWithArrangement { r: V0 + (rd as Reg), a: ARRANGEMENT4_S, cnt: 0 }
            }
        }
        ARG_VM_22_1_S_0_D_1 => {
            let sz = (x >> 22) & 1
            let rm = (x >> 16) & ((1 << 5) - 1)
            if sz == 0 {
                return S0 + (rm as Reg)
            } else {
                return D0 + (rm as Reg)
            }
        }
        ARG_VM_22_2_B_0_H_1_S_2_D_3 => {
            let size = (x >> 22) & ((1 << 2) - 1)
            let rm = (x >> 16) & ((1 << 5) - 1)
            if size == 0 {
                return B0 + (rm as Reg)
            } else if size == 1 {
                return H0 + (rm as Reg)
            } else if size == 2 {
                return S0 + (rm as Reg)
            } else {
                return D0 + (rm as Reg)
            }
        }
        ARG_VM_22_2_D_3 => {
            let size = (x >> 22) & ((1 << 2) - 1)
            let rm = (x >> 16) & ((1 << 5) - 1)
            if size == 3 {
                return D0 + (rm as Reg)
            } else {
                return nil
            }
        }
        ARG_VM_22_2_H_1_S_2 => {
            let size = (x >> 22) & ((1 << 2) - 1)
            let rm = (x >> 16) & ((1 << 5) - 1)
            if size == 1 {
                return H0 + (rm as Reg)
            } else if size == 2 {
                return S0 + (rm as Reg)
            } else {
                return nil
            }
        }
        ARG_VM_ARRANGEMENT_4_S => {
            let rm = (x >> 16) & ((1 << 5) - 1)
            return RegisterWithArrangement { r: V0 + (rm as Reg), a: ARRANGEMENT4_S, cnt: 0 }
        }
        ARG_VM_ARRANGEMENT_Q_8_B_0_16_B_1 => {
            let rm = (x >> 16) & ((1 << 5) - 1)
            let q = (x >> 30) & 1
            if q == 0 {
                return RegisterWithArrangement { r: V0 + (rm as Reg), a: ARRANGEMENT8_B, cnt: 0 }
            } else {
                return RegisterWithArrangement { r: V0 + (rm as Reg), a: ARRANGEMENT16_B, cnt: 0 }
            }
        }
        ARG_VM_ARRANGEMENT_SIZE_8_H_0_4_S_1_2_D_2 => {
            let rm = (x >> 16) & ((1 << 5) - 1)
            let size = (x >> 22) & 3
            if size == 0 {
                return RegisterWithArrangement { r: V0 + (rm as Reg), a: ARRANGEMENT8_H, cnt: 0 }
            } else if size == 1 {
                return RegisterWithArrangement { r: V0 + (rm as Reg), a: ARRANGEMENT4_S, cnt: 0 }
            } else if size == 2 {
                return RegisterWithArrangement { r: V0 + (rm as Reg), a: ARRANGEMENT2_D, cnt: 0 }
            }
            return nil
        }
        ARG_VM_ARRANGEMENT_SIZE_H_1_S_2_INDEX_SIZE_L_H_M_HLM_1_HL_2_1 => {
            let mutable a: Arrangement = 0
            let mutable index: uint32 = 0
            let mutable vm: uint32 = 0
            let rm = (x >> 16) & ((1 << 4) - 1)
            let size = (x >> 22) & 3
            let h = (x >> 11) & 1
            let l = (x >> 21) & 1
            let m = (x >> 20) & 1
            if size == 1 {
                a = ARRANGEMENT_H
                index = (h << 2) | (l << 1) | m
                vm = rm
            } else if size == 2 {
                a = ARRANGEMENT_S
                index = (h << 1) | l
                vm = (m << 4) | rm
            } else {
                return nil
            }
            return RegisterWithArrangementAndIndex { r: V0 + (vm as Reg), a: a, index: index as uint8, cnt: 0 }
        }
        ARG_VM_ARRANGEMENT_SIZE_Q_4_H_10_8_H_11_2_S_20_4_S_21 => {
            let rm = (x >> 16) & ((1 << 5) - 1)
            let size = (x >> 22) & 3
            let q = (x >> 30) & 1
            if size == 1 and q == 0 {
                return RegisterWithArrangement { r: V0 + (rm as Reg), a: ARRANGEMENT4_H, cnt: 0 }
            } else if size == 1 and q == 1 {
                return RegisterWithArrangement { r: V0 + (rm as Reg), a: ARRANGEMENT8_H, cnt: 0 }
            } else if size == 2 and q == 0 {
                return RegisterWithArrangement { r: V0 + (rm as Reg), a: ARRANGEMENT2_S, cnt: 0 }
            } else if size == 2 and q == 1 {
                return RegisterWithArrangement { r: V0 + (rm as Reg), a: ARRANGEMENT4_S, cnt: 0 }
            }
            return nil
        }
        ARG_VM_ARRANGEMENT_SIZE_Q_8_B_00_16_B_01 => {
            let rm = (x >> 16) & ((1 << 5) - 1)
            let size = (x >> 22) & 3
            let q = (x >> 30) & 1
            if size == 0 and q == 0 {
                return RegisterWithArrangement { r: V0 + (rm as Reg), a: ARRANGEMENT8_B, cnt: 0 }
            } else if size == 0 and q == 1 {
                return RegisterWithArrangement { r: V0 + (rm as Reg), a: ARRANGEMENT16_B, cnt: 0 }
            }
            return nil
        }
        ARG_VM_ARRANGEMENT_SIZE_Q_8_B_00_16_B_01_1_D_30_2_D_31 => {
            let rm = (x >> 16) & ((1 << 5) - 1)
            let size = (x >> 22) & 3
            let q = (x >> 30) & 1
            if size == 0 and q == 0 {
                return RegisterWithArrangement { r: V0 + (rm as Reg), a: ARRANGEMENT8_B, cnt: 0 }
            } else if size == 0 and q == 1 {
                return RegisterWithArrangement { r: V0 + (rm as Reg), a: ARRANGEMENT16_B, cnt: 0 }
            } else if size == 3 and q == 0 {
                return RegisterWithArrangement { r: V0 + (rm as Reg), a: ARRANGEMENT1_D, cnt: 0 }
            } else if size == 3 and q == 1 {
                return RegisterWithArrangement { r: V0 + (rm as Reg), a: ARRANGEMENT2_D, cnt: 0 }
            }
            return nil
        }
        ARG_VM_ARRANGEMENT_SIZE_Q_8_B_00_16_B_01_4_H_10_8_H_11_2_S_20_4_S_21 => {
            let rm = (x >> 16) & ((1 << 5) - 1)
            let size = (x >> 22) & 3
            let q = (x >> 30) & 1
            if size == 0 and q == 0 {
                return RegisterWithArrangement { r: V0 + (rm as Reg), a: ARRANGEMENT8_B, cnt: 0 }
            } else if size == 0 and q == 1 {
                return RegisterWithArrangement { r: V0 + (rm as Reg), a: ARRANGEMENT16_B, cnt: 0 }
            } else if size == 1 and q == 0 {
                return RegisterWithArrangement { r: V0 + (rm as Reg), a: ARRANGEMENT4_H, cnt: 0 }
            } else if size == 1 and q == 1 {
                return RegisterWithArrangement { r: V0 + (rm as Reg), a: ARRANGEMENT8_H, cnt: 0 }
            } else if size == 2 and q == 0 {
                return RegisterWithArrangement { r: V0 + (rm as Reg), a: ARRANGEMENT2_S, cnt: 0 }
            } else if size == 2 and q == 1 {
                return RegisterWithArrangement { r: V0 + (rm as Reg), a: ARRANGEMENT4_S, cnt: 0 }
            }
            return nil
        }
        ARG_VM_ARRANGEMENT_SIZE_Q_8_B_00_16_B_01_4_H_10_8_H_11_2_S_20_4_S_21_2_D_31 => {
            let rm = (x >> 16) & ((1 << 5) - 1)
            let size = (x >> 22) & 3
            let q = (x >> 30) & 1
            if size == 0 and q == 0 {
                return RegisterWithArrangement { r: V0 + (rm as Reg), a: ARRANGEMENT8_B, cnt: 0 }
            } else if size == 0 and q == 1 {
                return RegisterWithArrangement { r: V0 + (rm as Reg), a: ARRANGEMENT16_B, cnt: 0 }
            } else if size == 1 and q == 0 {
                return RegisterWithArrangement { r: V0 + (rm as Reg), a: ARRANGEMENT4_H, cnt: 0 }
            } else if size == 1 and q == 1 {
                return RegisterWithArrangement { r: V0 + (rm as Reg), a: ARRANGEMENT8_H, cnt: 0 }
            } else if size == 2 and q == 0 {
                return RegisterWithArrangement { r: V0 + (rm as Reg), a: ARRANGEMENT2_S, cnt: 0 }
            } else if size == 2 and q == 1 {
                return RegisterWithArrangement { r: V0 + (rm as Reg), a: ARRANGEMENT4_S, cnt: 0 }
            } else if size == 3 and q == 1 {
                return RegisterWithArrangement { r: V0 + (rm as Reg), a: ARRANGEMENT2_D, cnt: 0 }
            }
            return nil
        }
        ARG_VM_ARRANGEMENT_SZ_Q_2_S_00_4_S_01_2_D_11 => {
            let rm = (x >> 16) & ((1 << 5) - 1)
            let sz = (x >> 22) & 1
            let q = (x >> 30) & 1
            if sz == 0 and q == 0 {
                return RegisterWithArrangement { r: V0 + (rm as Reg), a: ARRANGEMENT2_S, cnt: 0 }
            } else if sz == 0 and q == 1 {
                return RegisterWithArrangement { r: V0 + (rm as Reg), a: ARRANGEMENT4_S, cnt: 0 }
            } else if sz == 1 and q == 1 {
                return RegisterWithArrangement { r: V0 + (rm as Reg), a: ARRANGEMENT2_D, cnt: 0 }
            }
            return nil
        }
        ARG_VM_ARRANGEMENT_SZ_S_0_D_1_INDEX_SZ_L_H_HL_00_H_10_1 => {
            let mutable a: Arrangement = 0
            let mutable index: uint32 = 0
            let rm = (x >> 16) & ((1 << 5) - 1)
            let sz = (x >> 22) & 1
            let h = (x >> 11) & 1
            let l = (x >> 21) & 1
            if sz == 0 {
                a = ARRANGEMENT_S
                index = (h << 1) | l
            } else if sz == 1 and l == 0 {
                a = ARRANGEMENT_D
                index = h
            } else {
                return nil
            }
            return RegisterWithArrangementAndIndex { r: V0 + (rm as Reg), a: a, index: index as uint8, cnt: 0 }
        }
        ARG_VN_19_4_B_1_H_2_S_4_D_8 => {
            let immh = (x >> 19) & ((1 << 4) - 1)
            let rn = (x >> 5) & ((1 << 5) - 1)
            if immh == 1 {
                return B0 + (rn as Reg)
            } else if immh >> 1 == 1 {
                return H0 + (rn as Reg)
            } else if immh >> 2 == 1 {
                return S0 + (rn as Reg)
            } else if immh >> 3 == 1 {
                return D0 + (rn as Reg)
            } else {
                return nil
            }
        }
        ARG_VN_19_4_D_8 => {
            let immh = (x >> 19) & ((1 << 4) - 1)
            let rn = (x >> 5) & ((1 << 5) - 1)
            if immh >> 3 == 1 {
                return D0 + (rn as Reg)
            } else {
                return nil
            }
        }
        ARG_VN_19_4_H_1_S_2_D_4 => {
            let immh = (x >> 19) & ((1 << 4) - 1)
            let rn = (x >> 5) & ((1 << 5) - 1)
            if immh == 1 {
                return H0 + (rn as Reg)
            } else if immh >> 1 == 1 {
                return S0 + (rn as Reg)
            } else if immh >> 2 == 1 {
                return D0 + (rn as Reg)
            } else {
                return nil
            }
        }
        ARG_VN_19_4_S_4_D_8 => {
            let immh = (x >> 19) & ((1 << 4) - 1)
            let rn = (x >> 5) & ((1 << 5) - 1)
            if immh >> 2 == 1 {
                return S0 + (rn as Reg)
            } else if immh >> 3 == 1 {
                return D0 + (rn as Reg)
            } else {
                return nil
            }
        }
        ARG_VN_1_ARRANGEMENT_16_B => {
            let rn = (x >> 5) & ((1 << 5) - 1)
            return RegisterWithArrangement { r: V0 + (rn as Reg), a: ARRANGEMENT16_B, cnt: 1 }
        }
        ARG_VN_22_1_D_1 => {
            let sz = (x >> 22) & 1
            let rn = (x >> 5) & ((1 << 5) - 1)
            if sz == 1 {
                return D0 + (rn as Reg)
            }
            return nil
        }
        ARG_VN_22_1_S_0_D_1 => {
            let sz = (x >> 22) & 1
            let rn = (x >> 5) & ((1 << 5) - 1)
            if sz == 0 {
                return S0 + (rn as Reg)
            } else {
                return D0 + (rn as Reg)
            }
        }
        ARG_VN_22_2_B_0_H_1_S_2_D_3 => {
            let size = (x >> 22) & ((1 << 2) - 1)
            let rn = (x >> 5) & ((1 << 5) - 1)
            if size == 0 {
                return B0 + (rn as Reg)
            } else if size == 1 {
                return H0 + (rn as Reg)
            } else if size == 2 {
                return S0 + (rn as Reg)
            } else {
                return D0 + (rn as Reg)
            }
        }
        ARG_VN_22_2_D_3 => {
            let size = (x >> 22) & ((1 << 2) - 1)
            let rn = (x >> 5) & ((1 << 5) - 1)
            if size == 3 {
                return D0 + (rn as Reg)
            } else {
                return nil
            }
        }
        ARG_VN_22_2_H_0_S_1_D_2 => {
            let size = (x >> 22) & ((1 << 2) - 1)
            let rn = (x >> 5) & ((1 << 5) - 1)
            if size == 0 {
                return H0 + (rn as Reg)
            } else if size == 1 {
                return S0 + (rn as Reg)
            } else if size == 2 {
                return D0 + (rn as Reg)
            } else {
                return nil
            }
        }
        ARG_VN_22_2_H_1_S_2 => {
            let size = (x >> 22) & ((1 << 2) - 1)
            let rn = (x >> 5) & ((1 << 5) - 1)
            if size == 1 {
                return H0 + (rn as Reg)
            } else if size == 2 {
                return S0 + (rn as Reg)
            } else {
                return nil
            }
        }
        ARG_VN_2_ARRANGEMENT_16_B => {
            let rn = (x >> 5) & ((1 << 5) - 1)
            return RegisterWithArrangement { r: V0 + (rn as Reg), a: ARRANGEMENT16_B, cnt: 2 }
        }
        ARG_VN_3_ARRANGEMENT_16_B => {
            let rn = (x >> 5) & ((1 << 5) - 1)
            return RegisterWithArrangement { r: V0 + (rn as Reg), a: ARRANGEMENT16_B, cnt: 3 }
        }
        ARG_VN_4_ARRANGEMENT_16_B => {
            let rn = (x >> 5) & ((1 << 5) - 1)
            return RegisterWithArrangement { r: V0 + (rn as Reg), a: ARRANGEMENT16_B, cnt: 4 }
        }
        ARG_VN_ARRANGEMENT_16_B => {
            let rn = (x >> 5) & ((1 << 5) - 1)
            return RegisterWithArrangement { r: V0 + (rn as Reg), a: ARRANGEMENT16_B, cnt: 0 }
        }
        ARG_VN_ARRANGEMENT_4_S => {
            let rn = (x >> 5) & ((1 << 5) - 1)
            return RegisterWithArrangement { r: V0 + (rn as Reg), a: ARRANGEMENT4_S, cnt: 0 }
        }
        ARG_VN_ARRANGEMENT_D_INDEX_1 => {
            let rn = (x >> 5) & ((1 << 5) - 1)
            return RegisterWithArrangementAndIndex { r: V0 + (rn as Reg), a: ARRANGEMENT_D, index: 1, cnt: 0 }
        }
        ARG_VN_ARRANGEMENT_D_INDEX_IMM5_1 => {
            let rn = (x >> 5) & ((1 << 5) - 1)
            let index = (x >> 20) & 1
            return RegisterWithArrangementAndIndex { r: V0 + (rn as Reg), a: ARRANGEMENT_D, index: index as uint8, cnt: 0 }
        }
        ARG_VN_ARRANGEMENT_IMM5_B_1_H_2_INDEX_IMM5_IMM5LT41GT_1_IMM5LT42GT_2_1 => {
            let mutable a: Arrangement = 0
            let mutable index: uint32 = 0
            let rn = (x >> 5) & ((1 << 5) - 1)
            let imm5 = (x >> 16) & ((1 << 5) - 1)
            if imm5 & 1 == 1 {
                a = ARRANGEMENT_B
                index = imm5 >> 1
            } else if imm5 & 2 == 2 {
                a = ARRANGEMENT_H
                index = imm5 >> 2
            } else {
                return nil
            }
            return RegisterWithArrangementAndIndex { r: V0 + (rn as Reg), a: a, index: index as uint8, cnt: 0 }
        }
        ARG_VN_ARRANGEMENT_IMM5_B_1_H_2_S_4_D_8_INDEX_IMM5_IMM4_IMM4LT30GT_1_IMM4LT31GT_2_IMM4LT32GT_4_IMM4LT3GT_8_1 => {
            let mutable a: Arrangement = 0
            let mutable index: uint32 = 0
            let rn = (x >> 5) & ((1 << 5) - 1)
            let imm5 = (x >> 16) & ((1 << 5) - 1)
            let imm4 = (x >> 11) & ((1 << 4) - 1)
            if imm5 & 1 == 1 {
                a = ARRANGEMENT_B
                index = imm4
            } else if imm5 & 2 == 2 {
                a = ARRANGEMENT_H
                index = imm4 >> 1
            } else if imm5 & 4 == 4 {
                a = ARRANGEMENT_S
                index = imm4 >> 2
            } else if imm5 & 8 == 8 {
                a = ARRANGEMENT_D
                index = imm4 >> 3
            } else {
                return nil
            }
            return RegisterWithArrangementAndIndex { r: V0 + (rn as Reg), a: a, index: index as uint8, cnt: 0 }
        }
        ARG_VN_ARRANGEMENT_IMM5_B_1_H_2_S_4_D_8_INDEX_IMM5_IMM5LT41GT_1_IMM5LT42GT_2_IMM5LT43GT_4_IMM5LT4GT_8_1 => {
            let mutable a: Arrangement = 0
            let mutable index: uint32 = 0
            let rn = (x >> 5) & ((1 << 5) - 1)
            let imm5 = (x >> 16) & ((1 << 5) - 1)
            if imm5 & 1 == 1 {
                a = ARRANGEMENT_B
                index = imm5 >> 1
            } else if imm5 & 2 == 2 {
                a = ARRANGEMENT_H
                index = imm5 >> 2
            } else if imm5 & 4 == 4 {
                a = ARRANGEMENT_S
                index = imm5 >> 3
            } else if imm5 & 8 == 8 {
                a = ARRANGEMENT_D
                index = imm5 >> 4
            } else {
                return nil
            }
            return RegisterWithArrangementAndIndex { r: V0 + (rn as Reg), a: a, index: index as uint8, cnt: 0 }
        }
        ARG_VN_ARRANGEMENT_IMM5_B_1_H_2_S_4_INDEX_IMM5_IMM5LT41GT_1_IMM5LT42GT_2_IMM5LT43GT_4_1 => {
            let mutable a: Arrangement = 0
            let mutable index: uint32 = 0
            let rn = (x >> 5) & ((1 << 5) - 1)
            let imm5 = (x >> 16) & ((1 << 5) - 1)
            if imm5 & 1 == 1 {
                a = ARRANGEMENT_B
                index = imm5 >> 1
            } else if imm5 & 2 == 2 {
                a = ARRANGEMENT_H
                index = imm5 >> 2
            } else if imm5 & 4 == 4 {
                a = ARRANGEMENT_S
                index = imm5 >> 3
            } else {
                return nil
            }
            return RegisterWithArrangementAndIndex { r: V0 + (rn as Reg), a: a, index: index as uint8, cnt: 0 }
        }
        ARG_VN_ARRANGEMENT_IMM5_D_8_INDEX_IMM5_1 => {
            let mutable a: Arrangement = 0
            let mutable index: uint32 = 0
            let rn = (x >> 5) & ((1 << 5) - 1)
            let imm5 = (x >> 16) & ((1 << 5) - 1)
            if imm5 & 15 == 8 {
                a = ARRANGEMENT_D
                index = imm5 >> 4
            } else {
                return nil
            }
            return RegisterWithArrangementAndIndex { r: V0 + (rn as Reg), a: a, index: index as uint8, cnt: 0 }
        }
        ARG_VN_ARRANGEMENT_IMMH_Q_SEE_ADVANCED_SIM_DMODIFIEDIMMEDIATE_00_2_S_40_4_S_41_2_D_81 => {
            let rn = (x >> 5) & ((1 << 5) - 1)
            let immh = (x >> 19) & ((1 << 4) - 1)
            let q = (x >> 30) & 1
            if immh >> 2 == 1 {
                if q == 0 {
                    return RegisterWithArrangement { r: V0 + (rn as Reg), a: ARRANGEMENT2_S, cnt: 0 }
                } else {
                    return RegisterWithArrangement { r: V0 + (rn as Reg), a: ARRANGEMENT4_S, cnt: 0 }
                }
            } else if immh >> 3 == 1 {
                if q == 1 {
                    return RegisterWithArrangement { r: V0 + (rn as Reg), a: ARRANGEMENT2_D, cnt: 0 }
                }
            }
            return nil
        }
        ARG_VN_ARRANGEMENT_IMMH_Q_SEE_ADVANCED_SIM_DMODIFIEDIMMEDIATE_00_8_B_10_16_B_11_4_H_20_8_H_21_2_S_40_4_S_41 => {
            let rn = (x >> 5) & ((1 << 5) - 1)
            let immh = (x >> 19) & ((1 << 4) - 1)
            let q = (x >> 30) & 1
            if immh == 1 {
                if q == 0 {
                    return RegisterWithArrangement { r: V0 + (rn as Reg), a: ARRANGEMENT8_B, cnt: 0 }
                } else {
                    return RegisterWithArrangement { r: V0 + (rn as Reg), a: ARRANGEMENT16_B, cnt: 0 }
                }
            } else if immh >> 1 == 1 {
                if q == 0 {
                    return RegisterWithArrangement { r: V0 + (rn as Reg), a: ARRANGEMENT4_H, cnt: 0 }
                } else {
                    return RegisterWithArrangement { r: V0 + (rn as Reg), a: ARRANGEMENT8_H, cnt: 0 }
                }
            } else if immh >> 2 == 1 {
                if q == 0 {
                    return RegisterWithArrangement { r: V0 + (rn as Reg), a: ARRANGEMENT2_S, cnt: 0 }
                } else {
                    return RegisterWithArrangement { r: V0 + (rn as Reg), a: ARRANGEMENT4_S, cnt: 0 }
                }
            }
            return nil
        }
        ARG_VN_ARRANGEMENT_IMMH_Q_SEE_ADVANCED_SIM_DMODIFIEDIMMEDIATE_00_8_B_10_16_B_11_4_H_20_8_H_21_2_S_40_4_S_41_2_D_81 => {
            let rn = (x >> 5) & ((1 << 5) - 1)
            let immh = (x >> 19) & ((1 << 4) - 1)
            let q = (x >> 30) & 1
            if immh == 1 {
                if q == 0 {
                    return RegisterWithArrangement { r: V0 + (rn as Reg), a: ARRANGEMENT8_B, cnt: 0 }
                } else {
                    return RegisterWithArrangement { r: V0 + (rn as Reg), a: ARRANGEMENT16_B, cnt: 0 }
                }
            } else if immh >> 1 == 1 {
                if q == 0 {
                    return RegisterWithArrangement { r: V0 + (rn as Reg), a: ARRANGEMENT4_H, cnt: 0 }
                } else {
                    return RegisterWithArrangement { r: V0 + (rn as Reg), a: ARRANGEMENT8_H, cnt: 0 }
                }
            } else if immh >> 2 == 1 {
                if q == 0 {
                    return RegisterWithArrangement { r: V0 + (rn as Reg), a: ARRANGEMENT2_S, cnt: 0 }
                } else {
                    return RegisterWithArrangement { r: V0 + (rn as Reg), a: ARRANGEMENT4_S, cnt: 0 }
                }
            } else if immh >> 3 == 1 {
                if q == 1 {
                    return RegisterWithArrangement { r: V0 + (rn as Reg), a: ARRANGEMENT2_D, cnt: 0 }
                }
            }
            return nil
        }
        ARG_VN_ARRANGEMENT_IMMH_SEE_ADVANCED_SIM_DMODIFIEDIMMEDIATE_0_8_H_1_4_S_2_2_D_4 => {
            let rn = (x >> 5) & ((1 << 5) - 1)
            let immh = (x >> 19) & ((1 << 4) - 1)
            if immh == 1 {
                return RegisterWithArrangement { r: V0 + (rn as Reg), a: ARRANGEMENT8_H, cnt: 0 }
            } else if immh >> 1 == 1 {
                return RegisterWithArrangement { r: V0 + (rn as Reg), a: ARRANGEMENT4_S, cnt: 0 }
            } else if immh >> 2 == 1 {
                return RegisterWithArrangement { r: V0 + (rn as Reg), a: ARRANGEMENT2_D, cnt: 0 }
            }
            return nil
        }
        ARG_VN_ARRANGEMENT_Q_8_B_0_16_B_1 => {
            let rn = (x >> 5) & ((1 << 5) - 1)
            let q = (x >> 30) & 1
            if q == 0 {
                return RegisterWithArrangement { r: V0 + (rn as Reg), a: ARRANGEMENT8_B, cnt: 0 }
            } else {
                return RegisterWithArrangement { r: V0 + (rn as Reg), a: ARRANGEMENT16_B, cnt: 0 }
            }
        }
        ARG_VN_ARRANGEMENT_Q_SZ_2_S_00_4_S_10_2_D_11 => {
            let rn = (x >> 5) & ((1 << 5) - 1)
            let q = (x >> 30) & 1
            let sz = (x >> 22) & 1
            if sz == 0 and q == 0 {
                return RegisterWithArrangement { r: V0 + (rn as Reg), a: ARRANGEMENT2_S, cnt: 0 }
            } else if sz == 0 and q == 1 {
                return RegisterWithArrangement { r: V0 + (rn as Reg), a: ARRANGEMENT4_S, cnt: 0 }
            } else if sz == 1 and q == 1 {
                return RegisterWithArrangement { r: V0 + (rn as Reg), a: ARRANGEMENT2_D, cnt: 0 }
            }
            return nil
        }
        ARG_VN_ARRANGEMENT_Q_SZ_4_S_10 => {
            let rn = (x >> 5) & ((1 << 5) - 1)
            let q = (x >> 30) & 1
            let sz = (x >> 22) & 1
            if sz == 0 and q == 1 {
                return RegisterWithArrangement { r: V0 + (rn as Reg), a: ARRANGEMENT4_S, cnt: 0 }
            }
            return nil
        }
        ARG_VN_ARRANGEMENT_S_INDEX_IMM5_IMM5LT41GT_1_IMM5LT42GT_2_IMM5LT43GT_4_1 => {
            let mutable index: uint32 = 0
            let rn = (x >> 5) & ((1 << 5) - 1)
            let imm5 = (x >> 16) & ((1 << 5) - 1)
            index = imm5 >> 3
            return RegisterWithArrangementAndIndex { r: V0 + (rn as Reg), a: ARRANGEMENT_S, index: index as uint8, cnt: 0 }
        }
        ARG_VN_ARRANGEMENT_SIZE_2_D_3 => {
            let rn = (x >> 5) & ((1 << 5) - 1)
            let size = (x >> 22) & 3
            if size == 3 {
                return RegisterWithArrangement { r: V0 + (rn as Reg), a: ARRANGEMENT2_D, cnt: 0 }
            }
            return nil
        }
        ARG_VN_ARRANGEMENT_SIZE_8_H_0_4_S_1_2_D_2 => {
            let rn = (x >> 5) & ((1 << 5) - 1)
            let size = (x >> 22) & 3
            if size == 0 {
                return RegisterWithArrangement { r: V0 + (rn as Reg), a: ARRANGEMENT8_H, cnt: 0 }
            } else if size == 1 {
                return RegisterWithArrangement { r: V0 + (rn as Reg), a: ARRANGEMENT4_S, cnt: 0 }
            } else if size == 2 {
                return RegisterWithArrangement { r: V0 + (rn as Reg), a: ARRANGEMENT2_D, cnt: 0 }
            }
            return nil
        }
        ARG_VN_ARRANGEMENT_SIZE_Q_4_H_10_8_H_11_2_S_20_4_S_21 => {
            let rn = (x >> 5) & ((1 << 5) - 1)
            let size = (x >> 22) & 3
            let q = (x >> 30) & 1
            if size == 1 and q == 0 {
                return RegisterWithArrangement { r: V0 + (rn as Reg), a: ARRANGEMENT4_H, cnt: 0 }
            } else if size == 1 and q == 1 {
                return RegisterWithArrangement { r: V0 + (rn as Reg), a: ARRANGEMENT8_H, cnt: 0 }
            } else if size == 2 and q == 0 {
                return RegisterWithArrangement { r: V0 + (rn as Reg), a: ARRANGEMENT2_S, cnt: 0 }
            } else if size == 2 and q == 1 {
                return RegisterWithArrangement { r: V0 + (rn as Reg), a: ARRANGEMENT4_S, cnt: 0 }
            }
            return nil
        }
        ARG_VN_ARRANGEMENT_SIZE_Q_8_B_00_16_B_01 => {
            let rn = (x >> 5) & ((1 << 5) - 1)
            let size = (x >> 22) & 3
            let q = (x >> 30) & 1
            if size == 0 and q == 0 {
                return RegisterWithArrangement { r: V0 + (rn as Reg), a: ARRANGEMENT8_B, cnt: 0 }
            } else if size == 0 and q == 1 {
                return RegisterWithArrangement { r: V0 + (rn as Reg), a: ARRANGEMENT16_B, cnt: 0 }
            }
            return nil
        }
        ARG_VN_ARRANGEMENT_SIZE_Q_8_B_00_16_B_01_1_D_30_2_D_31 => {
            let rn = (x >> 5) & ((1 << 5) - 1)
            let size = (x >> 22) & 3
            let q = (x >> 30) & 1
            if size == 0 and q == 0 {
                return RegisterWithArrangement { r: V0 + (rn as Reg), a: ARRANGEMENT8_B, cnt: 0 }
            } else if size == 0 and q == 1 {
                return RegisterWithArrangement { r: V0 + (rn as Reg), a: ARRANGEMENT16_B, cnt: 0 }
            } else if size == 3 and q == 0 {
                return RegisterWithArrangement { r: V0 + (rn as Reg), a: ARRANGEMENT1_D, cnt: 0 }
            } else if size == 3 and q == 1 {
                return RegisterWithArrangement { r: V0 + (rn as Reg), a: ARRANGEMENT2_D, cnt: 0 }
            }
            return nil
        }
        ARG_VN_ARRANGEMENT_SIZE_Q_8_B_00_16_B_01_4_H_10_8_H_11 => {
            let rn = (x >> 5) & ((1 << 5) - 1)
            let size = (x >> 22) & 3
            let q = (x >> 30) & 1
            if size == 0 and q == 0 {
                return RegisterWithArrangement { r: V0 + (rn as Reg), a: ARRANGEMENT8_B, cnt: 0 }
            } else if size == 0 and q == 1 {
                return RegisterWithArrangement { r: V0 + (rn as Reg), a: ARRANGEMENT16_B, cnt: 0 }
            } else if size == 1 and q == 0 {
                return RegisterWithArrangement { r: V0 + (rn as Reg), a: ARRANGEMENT4_H, cnt: 0 }
            } else if size == 1 and q == 1 {
                return RegisterWithArrangement { r: V0 + (rn as Reg), a: ARRANGEMENT8_H, cnt: 0 }
            }
            return nil
        }
        ARG_VN_ARRANGEMENT_SIZE_Q_8_B_00_16_B_01_4_H_10_8_H_11_2_S_20_4_S_21 => {
            let rn = (x >> 5) & ((1 << 5) - 1)
            let size = (x >> 22) & 3
            let q = (x >> 30) & 1
            if size == 0 and q == 0 {
                return RegisterWithArrangement { r: V0 + (rn as Reg), a: ARRANGEMENT8_B, cnt: 0 }
            } else if size == 0 and q == 1 {
                return RegisterWithArrangement { r: V0 + (rn as Reg), a: ARRANGEMENT16_B, cnt: 0 }
            } else if size == 1 and q == 0 {
                return RegisterWithArrangement { r: V0 + (rn as Reg), a: ARRANGEMENT4_H, cnt: 0 }
            } else if size == 1 and q == 1 {
                return RegisterWithArrangement { r: V0 + (rn as Reg), a: ARRANGEMENT8_H, cnt: 0 }
            } else if size == 2 and q == 0 {
                return RegisterWithArrangement { r: V0 + (rn as Reg), a: ARRANGEMENT2_S, cnt: 0 }
            } else if size == 2 and q == 1 {
                return RegisterWithArrangement { r: V0 + (rn as Reg), a: ARRANGEMENT4_S, cnt: 0 }
            }
            return nil
        }
        ARG_VN_ARRANGEMENT_SIZE_Q_8_B_00_16_B_01_4_H_10_8_H_11_2_S_20_4_S_21_2_D_31 => {
            let rn = (x >> 5) & ((1 << 5) - 1)
            let size = (x >> 22) & 3
            let q = (x >> 30) & 1
            if size == 0 and q == 0 {
                return RegisterWithArrangement { r: V0 + (rn as Reg), a: ARRANGEMENT8_B, cnt: 0 }
            } else if size == 0 and q == 1 {
                return RegisterWithArrangement { r: V0 + (rn as Reg), a: ARRANGEMENT16_B, cnt: 0 }
            } else if size == 1 and q == 0 {
                return RegisterWithArrangement { r: V0 + (rn as Reg), a: ARRANGEMENT4_H, cnt: 0 }
            } else if size == 1 and q == 1 {
                return RegisterWithArrangement { r: V0 + (rn as Reg), a: ARRANGEMENT8_H, cnt: 0 }
            } else if size == 2 and q == 0 {
                return RegisterWithArrangement { r: V0 + (rn as Reg), a: ARRANGEMENT2_S, cnt: 0 }
            } else if size == 2 and q == 1 {
                return RegisterWithArrangement { r: V0 + (rn as Reg), a: ARRANGEMENT4_S, cnt: 0 }
            } else if size == 3 and q == 1 {
                return RegisterWithArrangement { r: V0 + (rn as Reg), a: ARRANGEMENT2_D, cnt: 0 }
            }
            return nil
        }
        ARG_VN_ARRANGEMENT_SIZE_Q_8_B_00_16_B_01_4_H_10_8_H_11_4_S_21 => {
            let rn = (x >> 5) & ((1 << 5) - 1)
            let size = (x >> 22) & 3
            let q = (x >> 30) & 1
            if size == 0 and q == 0 {
                return RegisterWithArrangement { r: V0 + (rn as Reg), a: ARRANGEMENT8_B, cnt: 0 }
            } else if size == 0 and q == 1 {
                return RegisterWithArrangement { r: V0 + (rn as Reg), a: ARRANGEMENT16_B, cnt: 0 }
            } else if size == 1 and q == 0 {
                return RegisterWithArrangement { r: V0 + (rn as Reg), a: ARRANGEMENT4_H, cnt: 0 }
            } else if size == 1 and q == 1 {
                return RegisterWithArrangement { r: V0 + (rn as Reg), a: ARRANGEMENT8_H, cnt: 0 }
            } else if size == 2 and q == 1 {
                return RegisterWithArrangement { r: V0 + (rn as Reg), a: ARRANGEMENT4_S, cnt: 0 }
            }
            return nil
        }
        ARG_VN_ARRANGEMENT_SZ_2_D_1 => {
            let rn = (x >> 5) & ((1 << 5) - 1)
            let sz = (x >> 22) & 1
            if sz == 1 {
                return RegisterWithArrangement { r: V0 + (rn as Reg), a: ARRANGEMENT2_D, cnt: 0 }
            }
            return nil
        }
        ARG_VN_ARRANGEMENT_SZ_2_S_0_2_D_1 => {
            let rn = (x >> 5) & ((1 << 5) - 1)
            let sz = (x >> 22) & 1
            if sz == 0 {
                return RegisterWithArrangement { r: V0 + (rn as Reg), a: ARRANGEMENT2_S, cnt: 0 }
            } else {
                return RegisterWithArrangement { r: V0 + (rn as Reg), a: ARRANGEMENT2_D, cnt: 0 }
            }
        }
        ARG_VN_ARRANGEMENT_SZ_4_S_0_2_D_1 => {
            let rn = (x >> 5) & ((1 << 5) - 1)
            let sz = (x >> 22) & 1
            if sz == 0 {
                return RegisterWithArrangement { r: V0 + (rn as Reg), a: ARRANGEMENT4_S, cnt: 0 }
            } else {
                return RegisterWithArrangement { r: V0 + (rn as Reg), a: ARRANGEMENT2_D, cnt: 0 }
            }
        }
        ARG_VN_ARRANGEMENT_SZ_Q_2_S_00_4_S_01 => {
            let rn = (x >> 5) & ((1 << 5) - 1)
            let sz = (x >> 22) & 1
            let q = (x >> 30) & 1
            if sz == 0 and q == 0 {
                return RegisterWithArrangement { r: V0 + (rn as Reg), a: ARRANGEMENT2_S, cnt: 0 }
            } else if sz == 0 and q == 1 {
                return RegisterWithArrangement { r: V0 + (rn as Reg), a: ARRANGEMENT4_S, cnt: 0 }
            }
            return nil
        }
        ARG_VN_ARRANGEMENT_SZ_Q_2_S_00_4_S_01_2_D_11 => {
            let rn = (x >> 5) & ((1 << 5) - 1)
            let sz = (x >> 22) & 1
            let q = (x >> 30) & 1
            if sz == 0 and q == 0 {
                return RegisterWithArrangement { r: V0 + (rn as Reg), a: ARRANGEMENT2_S, cnt: 0 }
            } else if sz == 0 and q == 1 {
                return RegisterWithArrangement { r: V0 + (rn as Reg), a: ARRANGEMENT4_S, cnt: 0 }
            } else if sz == 1 and q == 1 {
                return RegisterWithArrangement { r: V0 + (rn as Reg), a: ARRANGEMENT2_D, cnt: 0 }
            }
            return nil
        }
        ARG_VN_ARRANGEMENT_SZ_Q_4_H_00_8_H_01_2_S_10_4_S_11 => {
            let rn = (x >> 5) & ((1 << 5) - 1)
            let sz = (x >> 22) & 1
            let q = (x >> 30) & 1
            if sz == 0 and q == 0 {
                return RegisterWithArrangement { r: V0 + (rn as Reg), a: ARRANGEMENT4_H, cnt: 0 }
            } else if sz == 0 and q == 1 {
                return RegisterWithArrangement { r: V0 + (rn as Reg), a: ARRANGEMENT8_H, cnt: 0 }
            } else if sz == 1 and q == 0 {
                return RegisterWithArrangement { r: V0 + (rn as Reg), a: ARRANGEMENT2_S, cnt: 0 }
            } else {
                return RegisterWithArrangement { r: V0 + (rn as Reg), a: ARRANGEMENT4_S, cnt: 0 }
            }
        }
        ARG_VT_1_ARRANGEMENT_B_INDEX_Q_S_SIZE_1 => {
            let rt = x & ((1 << 5) - 1)
            let q = (x >> 30) & 1
            let s_1 = (x >> 12) & 1
            let size = (x >> 10) & 3
            let index = (q << 3) | (s_1 << 2) | size
            return RegisterWithArrangementAndIndex { r: V0 + (rt as Reg), a: ARRANGEMENT_B, index: index as uint8, cnt: 1 }
        }
        ARG_VT_1_ARRANGEMENT_D_INDEX_Q_1 => {
            let rt = x & ((1 << 5) - 1)
            let index = (x >> 30) & 1
            return RegisterWithArrangementAndIndex { r: V0 + (rt as Reg), a: ARRANGEMENT_D, index: index as uint8, cnt: 1 }
        }
        ARG_VT_1_ARRANGEMENT_H_INDEX_Q_S_SIZE_1 => {
            let rt = x & ((1 << 5) - 1)
            let q = (x >> 30) & 1
            let s_1 = (x >> 12) & 1
            let size = (x >> 11) & 1
            let index = (q << 2) | (s_1 << 1) | size
            return RegisterWithArrangementAndIndex { r: V0 + (rt as Reg), a: ARRANGEMENT_H, index: index as uint8, cnt: 1 }
        }
        ARG_VT_1_ARRANGEMENT_S_INDEX_Q_S_1 => {
            let rt = x & ((1 << 5) - 1)
            let q = (x >> 30) & 1
            let s_1 = (x >> 12) & 1
            let index = (q << 1) | s_1
            return RegisterWithArrangementAndIndex { r: V0 + (rt as Reg), a: ARRANGEMENT_S, index: index as uint8, cnt: 1 }
        }
        ARG_VT_1_ARRANGEMENT_SIZE_Q_8_B_00_16_B_01_4_H_10_8_H_11_2_S_20_4_S_21_1_D_30_2_D_31 => {
            let rt = x & ((1 << 5) - 1)
            let q = (x >> 30) & 1
            let size = (x >> 10) & 3
            if size == 0 and q == 0 {
                return RegisterWithArrangement { r: V0 + (rt as Reg), a: ARRANGEMENT8_B, cnt: 1 }
            } else if size == 0 and q == 1 {
                return RegisterWithArrangement { r: V0 + (rt as Reg), a: ARRANGEMENT16_B, cnt: 1 }
            } else if size == 1 and q == 0 {
                return RegisterWithArrangement { r: V0 + (rt as Reg), a: ARRANGEMENT4_H, cnt: 1 }
            } else if size == 1 and q == 1 {
                return RegisterWithArrangement { r: V0 + (rt as Reg), a: ARRANGEMENT8_H, cnt: 1 }
            } else if size == 2 and q == 0 {
                return RegisterWithArrangement { r: V0 + (rt as Reg), a: ARRANGEMENT2_S, cnt: 1 }
            } else if size == 2 and q == 1 {
                return RegisterWithArrangement { r: V0 + (rt as Reg), a: ARRANGEMENT4_S, cnt: 1 }
            } else if size == 3 and q == 0 {
                return RegisterWithArrangement { r: V0 + (rt as Reg), a: ARRANGEMENT1_D, cnt: 1 }
            } else {
                return RegisterWithArrangement { r: V0 + (rt as Reg), a: ARRANGEMENT2_D, cnt: 1 }
            }
        }
        ARG_VT_2_ARRANGEMENT_B_INDEX_Q_S_SIZE_1 => {
            let rt = x & ((1 << 5) - 1)
            let q = (x >> 30) & 1
            let s_1 = (x >> 12) & 1
            let size = (x >> 10) & 3
            let index = (q << 3) | (s_1 << 2) | size
            return RegisterWithArrangementAndIndex { r: V0 + (rt as Reg), a: ARRANGEMENT_B, index: index as uint8, cnt: 2 }
        }
        ARG_VT_2_ARRANGEMENT_D_INDEX_Q_1 => {
            let rt = x & ((1 << 5) - 1)
            let index = (x >> 30) & 1
            return RegisterWithArrangementAndIndex { r: V0 + (rt as Reg), a: ARRANGEMENT_D, index: index as uint8, cnt: 2 }
        }
        ARG_VT_2_ARRANGEMENT_H_INDEX_Q_S_SIZE_1 => {
            let rt = x & ((1 << 5) - 1)
            let q = (x >> 30) & 1
            let s_1 = (x >> 12) & 1
            let size = (x >> 11) & 1
            let index = (q << 2) | (s_1 << 1) | size
            return RegisterWithArrangementAndIndex { r: V0 + (rt as Reg), a: ARRANGEMENT_H, index: index as uint8, cnt: 2 }
        }
        ARG_VT_2_ARRANGEMENT_S_INDEX_Q_S_1 => {
            let rt = x & ((1 << 5) - 1)
            let q = (x >> 30) & 1
            let s_1 = (x >> 12) & 1
            let index = (q << 1) | s_1
            return RegisterWithArrangementAndIndex { r: V0 + (rt as Reg), a: ARRANGEMENT_S, index: index as uint8, cnt: 2 }
        }
        ARG_VT_2_ARRANGEMENT_SIZE_Q_8_B_00_16_B_01_4_H_10_8_H_11_2_S_20_4_S_21_1_D_30_2_D_31 => {
            let rt = x & ((1 << 5) - 1)
            let q = (x >> 30) & 1
            let size = (x >> 10) & 3
            if size == 0 and q == 0 {
                return RegisterWithArrangement { r: V0 + (rt as Reg), a: ARRANGEMENT8_B, cnt: 2 }
            } else if size == 0 and q == 1 {
                return RegisterWithArrangement { r: V0 + (rt as Reg), a: ARRANGEMENT16_B, cnt: 2 }
            } else if size == 1 and q == 0 {
                return RegisterWithArrangement { r: V0 + (rt as Reg), a: ARRANGEMENT4_H, cnt: 2 }
            } else if size == 1 and q == 1 {
                return RegisterWithArrangement { r: V0 + (rt as Reg), a: ARRANGEMENT8_H, cnt: 2 }
            } else if size == 2 and q == 0 {
                return RegisterWithArrangement { r: V0 + (rt as Reg), a: ARRANGEMENT2_S, cnt: 2 }
            } else if size == 2 and q == 1 {
                return RegisterWithArrangement { r: V0 + (rt as Reg), a: ARRANGEMENT4_S, cnt: 2 }
            } else if size == 3 and q == 0 {
                return RegisterWithArrangement { r: V0 + (rt as Reg), a: ARRANGEMENT1_D, cnt: 2 }
            } else {
                return RegisterWithArrangement { r: V0 + (rt as Reg), a: ARRANGEMENT2_D, cnt: 2 }
            }
        }
        ARG_VT_2_ARRANGEMENT_SIZE_Q_8_B_00_16_B_01_4_H_10_8_H_11_2_S_20_4_S_21_2_D_31 => {
            let rt = x & ((1 << 5) - 1)
            let q = (x >> 30) & 1
            let size = (x >> 10) & 3
            if size == 0 and q == 0 {
                return RegisterWithArrangement { r: V0 + (rt as Reg), a: ARRANGEMENT8_B, cnt: 2 }
            } else if size == 0 and q == 1 {
                return RegisterWithArrangement { r: V0 + (rt as Reg), a: ARRANGEMENT16_B, cnt: 2 }
            } else if size == 1 and q == 0 {
                return RegisterWithArrangement { r: V0 + (rt as Reg), a: ARRANGEMENT4_H, cnt: 2 }
            } else if size == 1 and q == 1 {
                return RegisterWithArrangement { r: V0 + (rt as Reg), a: ARRANGEMENT8_H, cnt: 2 }
            } else if size == 2 and q == 0 {
                return RegisterWithArrangement { r: V0 + (rt as Reg), a: ARRANGEMENT2_S, cnt: 2 }
            } else if size == 2 and q == 1 {
                return RegisterWithArrangement { r: V0 + (rt as Reg), a: ARRANGEMENT4_S, cnt: 2 }
            } else if size == 3 and q == 1 {
                return RegisterWithArrangement { r: V0 + (rt as Reg), a: ARRANGEMENT2_D, cnt: 2 }
            }
            return nil
        }
        ARG_VT_3_ARRANGEMENT_B_INDEX_Q_S_SIZE_1 => {
            let rt = x & ((1 << 5) - 1)
            let q = (x >> 30) & 1
            let s_1 = (x >> 12) & 1
            let size = (x >> 10) & 3
            let index = (q << 3) | (s_1 << 2) | size
            return RegisterWithArrangementAndIndex { r: V0 + (rt as Reg), a: ARRANGEMENT_B, index: index as uint8, cnt: 3 }
        }
        ARG_VT_3_ARRANGEMENT_D_INDEX_Q_1 => {
            let rt = x & ((1 << 5) - 1)
            let index = (x >> 30) & 1
            return RegisterWithArrangementAndIndex { r: V0 + (rt as Reg), a: ARRANGEMENT_D, index: index as uint8, cnt: 3 }
        }
        ARG_VT_3_ARRANGEMENT_H_INDEX_Q_S_SIZE_1 => {
            let rt = x & ((1 << 5) - 1)
            let q = (x >> 30) & 1
            let s_1 = (x >> 12) & 1
            let size = (x >> 11) & 1
            let index = (q << 2) | (s_1 << 1) | size
            return RegisterWithArrangementAndIndex { r: V0 + (rt as Reg), a: ARRANGEMENT_H, index: index as uint8, cnt: 3 }
        }
        ARG_VT_3_ARRANGEMENT_S_INDEX_Q_S_1 => {
            let rt = x & ((1 << 5) - 1)
            let q = (x >> 30) & 1
            let s_1 = (x >> 12) & 1
            let index = (q << 1) | s_1
            return RegisterWithArrangementAndIndex { r: V0 + (rt as Reg), a: ARRANGEMENT_S, index: index as uint8, cnt: 3 }
        }
        ARG_VT_3_ARRANGEMENT_SIZE_Q_8_B_00_16_B_01_4_H_10_8_H_11_2_S_20_4_S_21_1_D_30_2_D_31 => {
            let rt = x & ((1 << 5) - 1)
            let q = (x >> 30) & 1
            let size = (x >> 10) & 3
            if size == 0 and q == 0 {
                return RegisterWithArrangement { r: V0 + (rt as Reg), a: ARRANGEMENT8_B, cnt: 3 }
            } else if size == 0 and q == 1 {
                return RegisterWithArrangement { r: V0 + (rt as Reg), a: ARRANGEMENT16_B, cnt: 3 }
            } else if size == 1 and q == 0 {
                return RegisterWithArrangement { r: V0 + (rt as Reg), a: ARRANGEMENT4_H, cnt: 3 }
            } else if size == 1 and q == 1 {
                return RegisterWithArrangement { r: V0 + (rt as Reg), a: ARRANGEMENT8_H, cnt: 3 }
            } else if size == 2 and q == 0 {
                return RegisterWithArrangement { r: V0 + (rt as Reg), a: ARRANGEMENT2_S, cnt: 3 }
            } else if size == 2 and q == 1 {
                return RegisterWithArrangement { r: V0 + (rt as Reg), a: ARRANGEMENT4_S, cnt: 3 }
            } else if size == 3 and q == 0 {
                return RegisterWithArrangement { r: V0 + (rt as Reg), a: ARRANGEMENT1_D, cnt: 3 }
            } else {
                return RegisterWithArrangement { r: V0 + (rt as Reg), a: ARRANGEMENT2_D, cnt: 3 }
            }
        }
        ARG_VT_3_ARRANGEMENT_SIZE_Q_8_B_00_16_B_01_4_H_10_8_H_11_2_S_20_4_S_21_2_D_31 => {
            let rt = x & ((1 << 5) - 1)
            let q = (x >> 30) & 1
            let size = (x >> 10) & 3
            if size == 0 and q == 0 {
                return RegisterWithArrangement { r: V0 + (rt as Reg), a: ARRANGEMENT8_B, cnt: 3 }
            } else if size == 0 and q == 1 {
                return RegisterWithArrangement { r: V0 + (rt as Reg), a: ARRANGEMENT16_B, cnt: 3 }
            } else if size == 1 and q == 0 {
                return RegisterWithArrangement { r: V0 + (rt as Reg), a: ARRANGEMENT4_H, cnt: 3 }
            } else if size == 1 and q == 1 {
                return RegisterWithArrangement { r: V0 + (rt as Reg), a: ARRANGEMENT8_H, cnt: 3 }
            } else if size == 2 and q == 0 {
                return RegisterWithArrangement { r: V0 + (rt as Reg), a: ARRANGEMENT2_S, cnt: 3 }
            } else if size == 2 and q == 1 {
                return RegisterWithArrangement { r: V0 + (rt as Reg), a: ARRANGEMENT4_S, cnt: 3 }
            } else if size == 3 and q == 1 {
                return RegisterWithArrangement { r: V0 + (rt as Reg), a: ARRANGEMENT2_D, cnt: 3 }
            }
            return nil
        }
        ARG_VT_4_ARRANGEMENT_B_INDEX_Q_S_SIZE_1 => {
            let rt = x & ((1 << 5) - 1)
            let q = (x >> 30) & 1
            let s_1 = (x >> 12) & 1
            let size = (x >> 10) & 3
            let index = (q << 3) | (s_1 << 2) | size
            return RegisterWithArrangementAndIndex { r: V0 + (rt as Reg), a: ARRANGEMENT_B, index: index as uint8, cnt: 4 }
        }
        ARG_VT_4_ARRANGEMENT_D_INDEX_Q_1 => {
            let rt = x & ((1 << 5) - 1)
            let index = (x >> 30) & 1
            return RegisterWithArrangementAndIndex { r: V0 + (rt as Reg), a: ARRANGEMENT_D, index: index as uint8, cnt: 4 }
        }
        ARG_VT_4_ARRANGEMENT_H_INDEX_Q_S_SIZE_1 => {
            let rt = x & ((1 << 5) - 1)
            let q = (x >> 30) & 1
            let s_1 = (x >> 12) & 1
            let size = (x >> 11) & 1
            let index = (q << 2) | (s_1 << 1) | size
            return RegisterWithArrangementAndIndex { r: V0 + (rt as Reg), a: ARRANGEMENT_H, index: index as uint8, cnt: 4 }
        }
        ARG_VT_4_ARRANGEMENT_S_INDEX_Q_S_1 => {
            let rt = x & ((1 << 5) - 1)
            let q = (x >> 30) & 1
            let s_1 = (x >> 12) & 1
            let index = (q << 1) | s_1
            return RegisterWithArrangementAndIndex { r: V0 + (rt as Reg), a: ARRANGEMENT_S, index: index as uint8, cnt: 4 }
        }
        ARG_VT_4_ARRANGEMENT_SIZE_Q_8_B_00_16_B_01_4_H_10_8_H_11_2_S_20_4_S_21_1_D_30_2_D_31 => {
            let rt = x & ((1 << 5) - 1)
            let q = (x >> 30) & 1
            let size = (x >> 10) & 3
            if size == 0 and q == 0 {
                return RegisterWithArrangement { r: V0 + (rt as Reg), a: ARRANGEMENT8_B, cnt: 4 }
            } else if size == 0 and q == 1 {
                return RegisterWithArrangement { r: V0 + (rt as Reg), a: ARRANGEMENT16_B, cnt: 4 }
            } else if size == 1 and q == 0 {
                return RegisterWithArrangement { r: V0 + (rt as Reg), a: ARRANGEMENT4_H, cnt: 4 }
            } else if size == 1 and q == 1 {
                return RegisterWithArrangement { r: V0 + (rt as Reg), a: ARRANGEMENT8_H, cnt: 4 }
            } else if size == 2 and q == 0 {
                return RegisterWithArrangement { r: V0 + (rt as Reg), a: ARRANGEMENT2_S, cnt: 4 }
            } else if size == 2 and q == 1 {
                return RegisterWithArrangement { r: V0 + (rt as Reg), a: ARRANGEMENT4_S, cnt: 4 }
            } else if size == 3 and q == 0 {
                return RegisterWithArrangement { r: V0 + (rt as Reg), a: ARRANGEMENT1_D, cnt: 4 }
            } else {
                return RegisterWithArrangement { r: V0 + (rt as Reg), a: ARRANGEMENT2_D, cnt: 4 }
            }
        }
        ARG_VT_4_ARRANGEMENT_SIZE_Q_8_B_00_16_B_01_4_H_10_8_H_11_2_S_20_4_S_21_2_D_31 => {
            let rt = x & ((1 << 5) - 1)
            let q = (x >> 30) & 1
            let size = (x >> 10) & 3
            if size == 0 and q == 0 {
                return RegisterWithArrangement { r: V0 + (rt as Reg), a: ARRANGEMENT8_B, cnt: 4 }
            } else if size == 0 and q == 1 {
                return RegisterWithArrangement { r: V0 + (rt as Reg), a: ARRANGEMENT16_B, cnt: 4 }
            } else if size == 1 and q == 0 {
                return RegisterWithArrangement { r: V0 + (rt as Reg), a: ARRANGEMENT4_H, cnt: 4 }
            } else if size == 1 and q == 1 {
                return RegisterWithArrangement { r: V0 + (rt as Reg), a: ARRANGEMENT8_H, cnt: 4 }
            } else if size == 2 and q == 0 {
                return RegisterWithArrangement { r: V0 + (rt as Reg), a: ARRANGEMENT2_S, cnt: 4 }
            } else if size == 2 and q == 1 {
                return RegisterWithArrangement { r: V0 + (rt as Reg), a: ARRANGEMENT4_S, cnt: 4 }
            } else if size == 3 and q == 1 {
                return RegisterWithArrangement { r: V0 + (rt as Reg), a: ARRANGEMENT2_D, cnt: 4 }
            }
            return nil
        }
        ARG_XNS_MEM_EXTEND_M_UXTW_2_LSL_3_SXTW_6_SXTX_7_0_0_4_1 => {
            return handle_mem_extend(x, 4, false)
        }
        ARG_XNS_MEM_OFFSET => {
            let rn = (X0 as RegSP) + (((x >> 5) & ((1 << 5) - 1)) as RegSP)
            return MemImmediate { base: rn, mode: ADDR_OFFSET, imm: 0 }
        }
        ARG_XNS_MEM_OPTIONAL_IMM12_16_UNSIGNED => {
            let rn = (X0 as RegSP) + (((x >> 5) & ((1 << 5) - 1)) as RegSP)
            let imm12 = (x >> 10) & ((1 << 12) - 1)
            return MemImmediate { base: rn, mode: ADDR_OFFSET, imm: (imm12 << 4) as int32 }
        }
        ARG_XNS_MEM_OPTIONAL_IMM7_16_SIGNED => {
            let rn = (X0 as RegSP) + (((x >> 5) & ((1 << 5) - 1)) as RegSP)
            let imm7 = (x >> 15) & ((1 << 7) - 1)
            return MemImmediate { base: rn, mode: ADDR_OFFSET, imm: (((imm7 << 4) as int32) << 21) >> 21 }
        }
        ARG_XNS_MEM_POST_FIXEDIMM_1 => {
            let rn = (X0 as RegSP) + (((x >> 5) & ((1 << 5) - 1)) as RegSP)
            return MemImmediate { base: rn, mode: ADDR_POST_INDEX, imm: 1 }
        }
        ARG_XNS_MEM_POST_FIXEDIMM_12 => {
            let rn = (X0 as RegSP) + (((x >> 5) & ((1 << 5) - 1)) as RegSP)
            return MemImmediate { base: rn, mode: ADDR_POST_INDEX, imm: 12 }
        }
        ARG_XNS_MEM_POST_FIXEDIMM_16 => {
            let rn = (X0 as RegSP) + (((x >> 5) & ((1 << 5) - 1)) as RegSP)
            return MemImmediate { base: rn, mode: ADDR_POST_INDEX, imm: 16 }
        }
        ARG_XNS_MEM_POST_FIXEDIMM_2 => {
            let rn = (X0 as RegSP) + (((x >> 5) & ((1 << 5) - 1)) as RegSP)
            return MemImmediate { base: rn, mode: ADDR_POST_INDEX, imm: 2 }
        }
        ARG_XNS_MEM_POST_FIXEDIMM_24 => {
            let rn = (X0 as RegSP) + (((x >> 5) & ((1 << 5) - 1)) as RegSP)
            return MemImmediate { base: rn, mode: ADDR_POST_INDEX, imm: 24 }
        }
        ARG_XNS_MEM_POST_FIXEDIMM_3 => {
            let rn = (X0 as RegSP) + (((x >> 5) & ((1 << 5) - 1)) as RegSP)
            return MemImmediate { base: rn, mode: ADDR_POST_INDEX, imm: 3 }
        }
        ARG_XNS_MEM_POST_FIXEDIMM_32 => {
            let rn = (X0 as RegSP) + (((x >> 5) & ((1 << 5) - 1)) as RegSP)
            return MemImmediate { base: rn, mode: ADDR_POST_INDEX, imm: 32 }
        }
        ARG_XNS_MEM_POST_FIXEDIMM_4 => {
            let rn = (X0 as RegSP) + (((x >> 5) & ((1 << 5) - 1)) as RegSP)
            return MemImmediate { base: rn, mode: ADDR_POST_INDEX, imm: 4 }
        }
        ARG_XNS_MEM_POST_FIXEDIMM_6 => {
            let rn = (X0 as RegSP) + (((x >> 5) & ((1 << 5) - 1)) as RegSP)
            return MemImmediate { base: rn, mode: ADDR_POST_INDEX, imm: 6 }
        }
        ARG_XNS_MEM_POST_FIXEDIMM_8 => {
            let rn = (X0 as RegSP) + (((x >> 5) & ((1 << 5) - 1)) as RegSP)
            return MemImmediate { base: rn, mode: ADDR_POST_INDEX, imm: 8 }
        }
        ARG_XNS_MEM_POST_IMM7_16_SIGNED => {
            let rn = (X0 as RegSP) + (((x >> 5) & ((1 << 5) - 1)) as RegSP)
            let imm7 = (x >> 15) & ((1 << 7) - 1)
            return MemImmediate { base: rn, mode: ADDR_POST_INDEX, imm: (((imm7 << 4) as int32) << 21) >> 21 }
        }
        ARG_XNS_MEM_POST_Q_16_0_32_1 => {
            let rn = (X0 as RegSP) + (((x >> 5) & ((1 << 5) - 1)) as RegSP)
            let q = (x >> 30) & 1
            return MemImmediate { base: rn, mode: ADDR_POST_INDEX, imm: ((q + 1) * 16) as int32 }
        }
        ARG_XNS_MEM_POST_Q_24_0_48_1 => {
            let rn = (X0 as RegSP) + (((x >> 5) & ((1 << 5) - 1)) as RegSP)
            let q = (x >> 30) & 1
            return MemImmediate { base: rn, mode: ADDR_POST_INDEX, imm: ((q + 1) * 24) as int32 }
        }
        ARG_XNS_MEM_POST_Q_32_0_64_1 => {
            let rn = (X0 as RegSP) + (((x >> 5) & ((1 << 5) - 1)) as RegSP)
            let q = (x >> 30) & 1
            return MemImmediate { base: rn, mode: ADDR_POST_INDEX, imm: ((q + 1) * 32) as int32 }
        }
        ARG_XNS_MEM_POST_Q_8_0_16_1 => {
            let rn = (X0 as RegSP) + (((x >> 5) & ((1 << 5) - 1)) as RegSP)
            let q = (x >> 30) & 1
            return MemImmediate { base: rn, mode: ADDR_POST_INDEX, imm: ((q + 1) * 8) as int32 }
        }
        ARG_XNS_MEM_POST_SIZE_1_0_2_1_4_2_8_3 => {
            let rn = (X0 as RegSP) + (((x >> 5) & ((1 << 5) - 1)) as RegSP)
            let size = (x >> 10) & 3
            return MemImmediate { base: rn, mode: ADDR_POST_INDEX, imm: (1 << size) as int32 }
        }
        ARG_XNS_MEM_POST_SIZE_2_0_4_1_8_2_16_3 => {
            let rn = (X0 as RegSP) + (((x >> 5) & ((1 << 5) - 1)) as RegSP)
            let size = (x >> 10) & 3
            return MemImmediate { base: rn, mode: ADDR_POST_INDEX, imm: (2 << size) as int32 }
        }
        ARG_XNS_MEM_POST_SIZE_3_0_6_1_12_2_24_3 => {
            let rn = (X0 as RegSP) + (((x >> 5) & ((1 << 5) - 1)) as RegSP)
            let size = (x >> 10) & 3
            return MemImmediate { base: rn, mode: ADDR_POST_INDEX, imm: (3 << size) as int32 }
        }
        ARG_XNS_MEM_POST_SIZE_4_0_8_1_16_2_32_3 => {
            let rn = (X0 as RegSP) + (((x >> 5) & ((1 << 5) - 1)) as RegSP)
            let size = (x >> 10) & 3
            return MemImmediate { base: rn, mode: ADDR_POST_INDEX, imm: (4 << size) as int32 }
        }
        ARG_XNS_MEM_POST_XM => {
            let rn = (X0 as RegSP) + (((x >> 5) & ((1 << 5) - 1)) as RegSP)
            let rm = (x >> 16) & ((1 << 5) - 1)
            return MemImmediate { base: rn, mode: ADDR_POST_REG, imm: rm as int32 }
        }
        ARG_XNS_MEM_WB_IMM7_16_SIGNED => {
            let rn = (X0 as RegSP) + (((x >> 5) & ((1 << 5) - 1)) as RegSP)
            let imm7 = (x >> 15) & ((1 << 7) - 1)
            return MemImmediate { base: rn, mode: ADDR_PRE_INDEX, imm: (((imm7 << 4) as int32) << 21) >> 21 }
        }
        _ => {
            return nil
        }
    }
}

function handle_extended_register(x: uint32, has_width: boolean) -> Arg {
    let s = (x >> 29) & 1
    let rm = (x >> 16) & ((1 << 5) - 1)
    let option = (x >> 13) & ((1 << 3) - 1)
    let imm3 = (x >> 10) & ((1 << 3) - 1)
    let rn = (x >> 5) & ((1 << 5) - 1)
    let rd = x & ((1 << 5) - 1)
    let is_32bit = not has_width
    let mutable rea = RegExtshiftAmount {}
    if has_width {
        if option & 0x3 != 0x3 {
            rea.reg = W0 + (rm as Reg)
        } else {
            rea.reg = X0 + (rm as Reg)
        }
    } else {
        rea.reg = W0 + (rm as Reg)
    }
    when option is {
        0 => {
            rea.ext_shift = UXTB_inner
        }
        1 => {
            rea.ext_shift = UXTH_inner
        }
        2 => {
            if is_32bit and (rn == 31 or (s == 0 and rd == 31)) {
                if imm3 != 0 {
                    rea.ext_shift = LSL_inner
                } else {
                    rea.ext_shift = 0 as ExtShift
                }
            } else {
                rea.ext_shift = UXTW
            }
        }
        3 => {
            if not is_32bit and (rn == 31 or (s == 0 and rd == 31)) {
                if imm3 != 0 {
                    rea.ext_shift = LSL_inner
                } else {
                    rea.ext_shift = 0 as ExtShift
                }
            } else {
                rea.ext_shift = UXTX
            }
        }
        4 => {
            rea.ext_shift = SXTB_inner
        }
        5 => {
            rea.ext_shift = SXTH_inner
        }
        6 => {
            rea.ext_shift = SXTW_inner
        }
        7 => {
            rea.ext_shift = SXTX
        }
    }
    rea.show_zero = false
    rea.amount = imm3 as uint8
    return rea
}

function handle_immediate_shifted_register(x: uint32, max: uint8, is_w: boolean, has_ror: boolean) -> Arg {
    let mutable rsa = RegExtshiftAmount {}
    if is_w {
        rsa.reg = W0 + (((x >> 16) & ((1 << 5) - 1)) as Reg)
    } else {
        rsa.reg = X0 + (((x >> 16) & ((1 << 5) - 1)) as Reg)
    }
    when (x >> 22) & 0x3 is {
        0 => {
            rsa.ext_shift = LSL_inner
        }
        1 => {
            rsa.ext_shift = LSR_inner
        }
        2 => {
            rsa.ext_shift = ASR_inner
        }
        3 => {
            if has_ror {
                rsa.ext_shift = ROR_inner
            } else {
                return nil
            }
        }
    }
    rsa.show_zero = true
    rsa.amount = ((x >> 10) & ((1 << 6) - 1)) as uint8
    if rsa.amount == 0 and rsa.ext_shift == LSL_inner {
        rsa.ext_shift = 0 as ExtShift
    } else if rsa.amount > max {
        return nil
    }
    return rsa
}

function handle_mem_extend(x: uint32, mult: uint8, absent: boolean) -> Arg {
    let mutable extend: ExtShift = 0
    let mutable rm: Reg = 0
    let option = (x >> 13) & ((1 << 3) - 1)
    let rn = (X0 as RegSP) + (((x >> 5) & ((1 << 5) - 1)) as RegSP)
    if option & 1 != 0 {
        rm = (X0 as Reg) + (((x >> 16) & ((1 << 5) - 1)) as Reg)
    } else {
        rm = (W0 as Reg) + (((x >> 16) & ((1 << 5) - 1)) as Reg)
    }
    when option is {
        2 => {
            extend = UXTW
        }
        3 => {
            extend = LSL_inner
        }
        6 => {
            extend = SXTW_inner
        }
        7 => {
            extend = SXTX
        }
        _ => {
            return nil
        }
    }
    let amount = (((x >> 12) & 1) as uint8) * mult
    return MemExtend { base: rn, index: rm, extend: extend, amount: amount, shift_must_be_zero: absent }
}

function handle_bitmasks(x: uint32, datasize: uint8) -> Arg {
    let mutable length: uint8 = 0
    let mutable levels: uint8 = 0
    let mutable esize: uint8 = 0
    let mutable i: uint8 = 0
    let mutable welem: uint64 = 0
    let mutable wmask: uint64 = 0
    let n = (x >> 22) & 1
    let imms = ((x >> 10) & ((1 << 6) - 1)) as uint8
    let immr = ((x >> 16) & ((1 << 6) - 1)) as uint8
    if n != 0 {
        length = 6
    } else if imms & 32 == 0 {
        length = 5
    } else if imms & 16 == 0 {
        length = 4
    } else if imms & 8 == 0 {
        length = 3
    } else if imms & 4 == 0 {
        length = 2
    } else if imms & 2 == 0 {
        length = 1
    } else {
        return nil
    }
    levels = (1 << length) - 1
    let s = imms & levels
    let r = immr & levels
    esize = 1 << length
    if esize > datasize {
        return nil
    }
    welem = (1 << (s + 1)) - 1
    let mutable ror = (welem >> r) | (welem << (esize - r))
    ror &= (1 << esize) - 1
    wmask = 0
    {
        i = 0
        while i < datasize {
            wmask = (wmask << esize) | ror
            i += esize
        }
    }
    return Imm64 { imm: wmask, decimal: false }
}
