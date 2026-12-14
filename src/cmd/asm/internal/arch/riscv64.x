// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file encapsulates some of the odd characteristics of the RISCV64
// instruction set, to minimize its interaction with the core of the
// assembler.

// Translated from go1.27.5 src/cmd/asm/internal/arch/riscv64.go
module arch

import cmd.internal.obj
import cmd.internal.obj.riscv
import fmt

// is_riscv64_amo reports whether op is an AMO instruction that requires
// special handling.
export function is_riscv64_amo(op: obj::As) -> boolean {
    when op is {
        riscv::ASCW | riscv::ASCD | riscv::AAMOSWAPW | riscv::AAMOSWAPD | riscv::AAMOADDW | riscv::AAMOADDD | riscv::AAMOANDW | riscv::AAMOANDD | riscv::AAMOORW | riscv::AAMOORD | riscv::AAMOXORW | riscv::AAMOXORD | riscv::AAMOMINW | riscv::AAMOMIND | riscv::AAMOMINUW | riscv::AAMOMINUD | riscv::AAMOMAXW | riscv::AAMOMAXD | riscv::AAMOMAXUW | riscv::AAMOMAXUD => {
            return true
        }
    }
    return false
}

// is_riscv64_v_type_i reports whether op is a vtype immediate instruction that
// requires special handling.
export function is_riscv64_v_type_i(op: obj::As) -> boolean {
    return op == riscv::AVSETVLI or op == riscv::AVSETIVLI
}

// is_riscv64_csro reports whether the op is an instruction that uses
// CSR symbolic names and whether that instruction expects a register
// or an immediate source operand.
export function is_riscv64_csro(op: obj::As) -> (boolean, boolean) {
    let mutable imm: boolean = false
    let mutable ok: boolean = false
    when op is {
        riscv::ACSRRCI | riscv::ACSRRSI | riscv::ACSRRWI => {
            imm = true
            {
                ok = true
            }
        }
        riscv::ACSRRC | riscv::ACSRRS | riscv::ACSRRW => {
            ok = true
        }
    }
    return (imm, ok)
}

// is_riscv64_pseudo_csro reports whether the op is a pseudo instruction
// that uses CSR symbolic names, whether that instruction expects a register
// or an immediate source operand and what the expected index of the operand
// containing the CSR name should be.
export function is_riscv64_pseudo_csro(op: obj::As) -> (boolean, integer, boolean) {
    let mutable imm: boolean = false
    let mutable index: integer = 0
    let mutable ok: boolean = false
    when op is {
        riscv::ACSRCI | riscv::ACSRSI | riscv::ACSRWI => {
            (imm, index, ok) = (true, 1, true)
        }
        riscv::ACSRC | riscv::ACSRS | riscv::ACSRW => {
            (imm, index, ok) = (false, 1, true)
        }
        riscv::ACSRR => {
            (imm, index, ok) = (false, 0, true)
        }
    }
    return (imm, index, ok)
}

let mutable riscv64_special_operand_inner: {string: riscv::SpecialOperand} = nil

// riscv64_special_operand returns the internal representation of a special operand.
export function riscv64_special_operand(name: string) -> riscv::SpecialOperand {
    if riscv64_special_operand_inner == nil {
        riscv64_special_operand_inner = ({string: riscv::SpecialOperand})::new()
        {
            let mutable opd = riscv::SPOP_RVV_BEGIN
            while opd < riscv::SPOP_RVV_END {
                riscv64_special_operand_inner[opd.string()] = opd
                opd += 1
            }
        }
        for (csr_code, csr_name) in riscv::cs_rs {
            {
                let (_, ok) = riscv64_special_operand_inner[csr_name]
                if ok {
                    panic(fmt::sprintf("riscv64 special operand %q redefined", csr_name))
                }
            }
            riscv64_special_operand_inner[csr_name] = ((csr_code as integer) + (riscv::SPOP_CSR_BEGIN as integer)) as riscv::SpecialOperand
        }
        {
            let mutable opd = riscv::SPOP_FENCE_BEGIN + 1
            while opd < riscv::SPOP_FENCE_END {
                riscv64_special_operand_inner[opd.string()] = opd
                opd += 1
            }
        }
    }
    {
        let (opd, ok) = riscv64_special_operand_inner[name]
        if ok {
            return opd
        }
    }
    return riscv::SPOP_END
}

// riscv64_validate_vector_type reports whether the given configuration is a
// valid vector type.
export function riscv64_validate_vector_type(vsew: int64, vlmul: int64, vtail: int64, vmask: int64) -> Error {
    let (_, err) = riscv::encode_vector_type(vsew, vlmul, vtail, vmask)
    return err
}
