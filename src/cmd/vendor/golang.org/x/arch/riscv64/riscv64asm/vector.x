// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/arch/riscv64/riscv64asm/vector.go
module riscv64asm

function implicit_mask(inst_op: Op) -> boolean {
    when inst_op is {
        VADC_VIM | VADC_VVM | VADC_VXM | VFMERGE_VFM | VMADC_VIM | VMADC_VVM | VMADC_VXM | VMERGE_VIM | VMERGE_VVM | VMERGE_VXM | VMSBC_VVM | VMSBC_VXM | VSBC_VVM | VSBC_VXM => {
            return true
        }
        _ => {
            return false
        }
    }
}

function ima_or_fma(inst_op: Op) -> boolean {
    when inst_op is {
        VFMACC_VF | VFMACC_VV | VFMADD_VF | VFMADD_VV | VFMSAC_VF | VFMSAC_VV | VFMSUB_VF | VFMSUB_VV | VFNMACC_VF | VFNMACC_VV | VFNMADD_VF | VFNMADD_VV | VFNMSAC_VF | VFNMSAC_VV | VFNMSUB_VF | VFNMSUB_VV | VFWMACC_VF | VFWMACC_VV | VFWMSAC_VF | VFWMSAC_VV | VFWNMACC_VF | VFWNMACC_VV | VFWNMSAC_VF | VFWNMSAC_VV | VMACC_VV | VMACC_VX | VMADD_VV | VMADD_VX | VNMSAC_VV | VNMSAC_VX | VNMSUB_VV | VNMSUB_VX | VWMACCSU_VV | VWMACCSU_VX | VWMACCUS_VX | VWMACCU_VV | VWMACCU_VX | VWMACC_VV | VWMACC_VX => {
            return true
        }
        _ => {
            return false
        }
    }
}

function pseudo_rvv_load(inst_op: Op) -> string {
    when inst_op is {
        VL1_RE8_V => {
            return "VL1R.V"
        }
        VL2_RE8_V => {
            return "VL2R.V"
        }
        VL4_RE8_V => {
            return "VL4R.V"
        }
        VL8_RE8_V => {
            return "VL8R.V"
        }
    }
    return ""
}

function pseudo_rvv_arith(inst_op: Op, raw_args: [Arg], mutable args: [string]) -> (string, [string]) {
    let mutable op: string = ""
    when inst_op is {
        VRSUB_VX => {
            {
                let (v, ok) = try_as<Reg>(raw_args[1])
                if ok and v == X0 {
                    op = "VNEG.V"
                    args = args[..<1].extend(args[2..])
                }
            }
        }
        VWADD_VX => {
            {
                let (v, ok) = try_as<Reg>(raw_args[1])
                if ok and v == X0 {
                    op = "VWCVT.X.X.V"
                    args = args[..<1].extend(args[2..])
                }
            }
        }
        VWADDU_VX => {
            {
                let (v, ok) = try_as<Reg>(raw_args[1])
                if ok and v == X0 {
                    op = "VWCVTU.X.X.V"
                    args = args[..<1].extend(args[2..])
                }
            }
        }
        VXOR_VI => {
            {
                let (v, ok) = try_as<Simm>(raw_args[1])
                if ok and v.imm == -1 {
                    op = "VNOT.V"
                    args = args[..<1].extend(args[2..])
                }
            }
        }
        VNSRL_WX => {
            {
                let (v, ok) = try_as<Reg>(raw_args[1])
                if ok and v == X0 {
                    op = "VNCVT.X.X.W"
                    args = args[..<1].extend(args[2..])
                }
            }
        }
        VFSGNJN_VV => {
            let (vs2, ok1) = try_as<Reg>(raw_args[0])
            let (vs1, ok2) = try_as<Reg>(raw_args[1])
            if ok1 and ok2 and vs1 == vs2 {
                op = "VFNEG.V"
                args = args[1..]
            }
        }
        VFSGNJX_VV => {
            let (vs2, ok1) = try_as<Reg>(raw_args[0])
            let (vs1, ok2) = try_as<Reg>(raw_args[1])
            if ok1 and ok2 and vs1 == vs2 {
                op = "VFABS.V"
                args = args[1..]
            }
        }
        VMAND_MM => {
            let (vs2, ok1) = try_as<Reg>(raw_args[0])
            let (vs1, ok2) = try_as<Reg>(raw_args[1])
            if ok1 and ok2 and vs1 == vs2 {
                op = "VMMV.M"
                args = args[1..]
            }
        }
        VMXOR_MM => {
            let (vs2, ok1) = try_as<Reg>(raw_args[0])
            let (vs1, ok2) = try_as<Reg>(raw_args[1])
            let (vd, ok3) = try_as<Reg>(raw_args[2])
            if ok1 and ok2 and ok3 and vs1 == vs2 and vd == vs1 {
                op = "VMCLR.M"
                args = args[2..]
            }
        }
        VMXNOR_MM => {
            let (vs2, ok1) = try_as<Reg>(raw_args[0])
            let (vs1, ok2) = try_as<Reg>(raw_args[1])
            let (vd, ok3) = try_as<Reg>(raw_args[2])
            if ok1 and ok2 and ok3 and vs1 == vs2 and vd == vs1 {
                op = "VMSET.M"
                args = args[2..]
            }
        }
        VMNAND_MM => {
            let (vs2, ok1) = try_as<Reg>(raw_args[0])
            let (vs1, ok2) = try_as<Reg>(raw_args[1])
            if ok1 and ok2 and vs1 == vs2 {
                op = "VMNOT.M"
                args = args[1..]
            }
        }
    }
    return (op, args)
}
