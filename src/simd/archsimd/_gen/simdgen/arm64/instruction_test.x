// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/simd/archsimd/_gen/simdgen/arm64/instruction_test.go
module arm64

import flag
import fmt
import os
import reflect
import regexp
import sort
import testing

let arm64_path = flag::string("arm64Path", "", "Path to ARM64 XML definitions")

function require_equal(mutable t: &testing::T, expected: any, actual: any) -> boolean {
    t.common.helper()
    if not reflect::deep_equal(expected, actual) {
        t.common.errorf("❌ expected %v, got %v", expected, actual)
        return false
    }
    if expected != nil {
        when reflect::type_of(expected).kind() is {
            reflect::SLICE | reflect::ARRAY => {
                t.common.logf("✅ %v", expected)
            }
        }
    }
    return true
}

function match_equal(mutable t: &testing::T, expected: any, actual: any) -> boolean {
    t.common.helper()
    let eq = reflect::deep_equal(expected, actual)
    if eq and expected != nil {
        when reflect::type_of(expected).kind() is {
            reflect::SLICE | reflect::ARRAY => {
                t.common.logf("✅ %v", expected)
            }
        }
    }
    return eq
}

function arngs(mutable t: &testing::T, mutable instr: &Instruction, expected_arrangements: [string], expected_shape: ArngShape) {
    t.common.helper()
    let (actual_arrangements, actual_shape) = instr.arrangements()
    let mutable actual_strings = ([string])::with_length(actual_arrangements.length())
    for (i, arr) in actual_arrangements {
        actual_strings[i] = fmt::sprintf("%s%d:%s", arr.base_type, arr.elem_bits, arr.arrangement)
    }
    sort::strings(actual_strings)
    sort::strings(expected_arrangements)
    require_equal(t, expected_arrangements, actual_strings)
    require_equal(t, expected_shape, actual_shape)
}

function ops(mutable t: &testing::T, mutable instr: &Instruction, expected_ops: [string], equal: (&testing::T, any, any) -> boolean) -> boolean {
    t.common.helper()
    let templates = instr.templates()
    if not equal(t, 1, templates.length()) {
        return false
    }
    let template = templates[0]
    let operands = template.operands
    let mutable actual_ops: [string] = nil
    for operand in operands {
        let op_str = fmt::sprintf("%s:%d", operand.type.string(), operand.asm_pos)
        actual_ops = actual_ops.appending(op_str)
    }
    return equal(t, expected_ops, actual_ops)
}

function match_ops(expected_ops: [string]) -> (&testing::T, &Instruction) -> boolean {
    return function(t: &testing::T, instr: &Instruction) -> boolean {
        return ops(t, instr, expected_ops, match_equal)
    }
}

function require_ops(expected_ops: [string]) -> (&testing::T, &Instruction) -> boolean {
    return function(t: &testing::T, instr: &Instruction) -> boolean {
        return ops(t, instr, expected_ops, require_equal)
    }
}

function require_arngs(expected_arngs: [string], expected_shape: ArngShape) -> (&testing::T, &Instruction) -> unit {
    return function(t: &testing::T, instr: &Instruction) {
        arngs(t, instr, expected_arngs, expected_shape)
    }
}

function emits_defs(expected_count: integer) -> (&testing::T, &Instruction) -> unit {
    return function(t: &testing::T, mutable instr: &Instruction) {
        let values = instr.emit_all()
        require_equal(t, expected_count, values.length())
    }
}

// Operand patterns
let binary = ["VReg:0", "VReg:1", "VReg:2"]

let unary = ["VReg:0", "VReg:1"]

let two_args_result_in_arg0 = ["VReg:0", "VReg:0", "VReg:1"]

let unary_with_imm = ["VReg:0", "Imm:2", "VReg:1"]

let unary_with_imm_result_in_arg0 = ["VReg:0", "Imm:2", "VReg:0", "VReg:1"]

let binary_with_imm = ["VReg:0", "Imm:3", "VReg:1", "VReg:2"]

let elem_to_vreg = ["VReg:0", "Imm:1", "VReg:1"]

let insert_from_lane = ["VReg:0", "Imm:0", "Imm:1", "VReg:0", "VReg:1"]

let insert_from_g_reg = ["VReg:0", "Imm:0", "VReg:0", "GReg:1"]

let three_args_result_in_arg0 = ["VReg:0", "VReg:0", "VReg:1", "VReg:2"]

let four_operands = ["VReg:0", "VReg:1", "VReg:2", "VReg:3"]

let elem_to_g_reg = ["GReg:0", "Imm:1", "VReg:1"]

// Arrangement patterns
let float_s32 = ["float32:4S"]

let floating = ["float32:2S", "float32:4S", "float64:2D"]

let bitwise16_b = ["int8:16B", "uint8:16B"]

let integer2_d = ["int64:2D", "uint64:2D"]

let integer_up_to8_bits = ["int8:16B", "int8:8B", "uint8:16B", "uint8:8B"]

let integer_up_to16_bits = ["int16:4H", "int16:8H", "uint16:4H", "uint16:8H"].extend(integer_up_to8_bits)

let integer_up_to32_bits = ["int32:2S", "int32:4S", "uint32:2S", "uint32:4S"].extend(integer_up_to16_bits)

let integer_wide_only = ["int16:8H", "int32:4S", "int64:2D", "uint16:8H", "uint32:4S", "uint64:2D"]

let polynomial_arrngs = ["int8:8B", "int8:16B", "int64:1D", "int64:2D", "uint8:8B", "uint8:16B", "uint64:1D", "uint64:2D"]

let integer32_and8_bits = ["int32:2S", "int32:4S", "uint32:2S", "uint32:4S"].extend(integer_up_to8_bits)

let addv_arngs = ["int32:4S", "uint32:4S"].extend(integer_up_to16_bits)

let integer_val = ["int64:2D", "uint64:2D"].extend(integer_up_to32_bits)

let integer_with1_d = ["int64:1D", "uint64:1D"].extend(integer_val)

let all_arngs = ([string])::with_length(0).extend(floating).extend(integer_val)

let bitwise = [
    "int8:16B", "uint8:16B", "int8:8B", "uint8:8B", "int16:16B", "uint16:16B", "int16:8B",
    "uint16:8B", "int32:16B", "uint32:16B", "int32:8B", "uint32:8B", "int64:16B", "uint64:16B"
]

let fullwidth = [
    "float32:4S", "float64:2D", "int8:16B", "int16:8H", "int32:4S", "int64:2D", "uint8:16B",
    "uint16:8H", "uint32:4S", "uint64:2D"
]

export struct Arm64InstructionTestSpec {
    export pattern: string,
    export op_match: (&testing::T, &Instruction) -> boolean,
    export arng_test: (&testing::T, &Instruction) -> unit,
    export emit_all_test: (&testing::T, &Instruction) -> unit,
}

let arm64_instruction_tests: [Arm64InstructionTestSpec] = [Arm64InstructionTestSpec {
    pattern: "^((UQ|SQ)?ADD|(UQ|SQ)?SUB)$",
    op_match: require_ops(binary),
    arng_test: require_arngs(integer_val, DEFAULT_ARNGS),
    emit_all_test: emits_defs(14),
}, Arm64InstructionTestSpec {
    pattern: "^ADDP$",
    op_match: match_ops(binary),
    arng_test: require_arngs(integer_val, DEFAULT_ARNGS),
    emit_all_test: emits_defs(14),
}, Arm64InstructionTestSpec {
    pattern: "^ADDP$",
    op_match: match_ops(unary),
    arng_test: require_arngs(["int64:2D", "uint64:2D"], DEFAULT_ARNGS),
    emit_all_test: emits_defs(2),
}, Arm64InstructionTestSpec {
    pattern: "^FADDP$",
    op_match: match_ops(binary),
    arng_test: require_arngs(floating, DEFAULT_ARNGS),
    emit_all_test: emits_defs(3),
}, Arm64InstructionTestSpec {
    pattern: "^FADDP$",
    op_match: match_ops(unary),
    arng_test: require_arngs(["float32:2S", "float64:2D"], DEFAULT_ARNGS),
    emit_all_test: emits_defs(2),
}, Arm64InstructionTestSpec {
    pattern: "^SABA$",
    op_match: match_ops(three_args_result_in_arg0),
    arng_test: require_arngs(integer_up_to32_bits, DEFAULT_ARNGS),
    emit_all_test: emits_defs(12),
}, Arm64InstructionTestSpec {
    pattern: "^SABAL$",
    op_match: match_ops(three_args_result_in_arg0),
    arng_test: require_arngs(integer_up_to32_bits, LONG_ARNGS),
    emit_all_test: emits_defs(12),
}, Arm64InstructionTestSpec {
    pattern: "^F(ADD|SUB|DIV)$",
    op_match: require_ops(binary),
    arng_test: require_arngs(floating, DEFAULT_ARNGS),
    emit_all_test: emits_defs(3),
}, Arm64InstructionTestSpec {
    pattern: "^(AND|ORR|EOR|BIC|ORN)$",
    op_match: match_ops(binary),
    arng_test: require_arngs(bitwise, DEFAULT_ARNGS),
    emit_all_test: emits_defs(14),
}, Arm64InstructionTestSpec {
    pattern: "^NOT$",
    op_match: require_ops(unary),
    arng_test: require_arngs(bitwise, DEFAULT_ARNGS),
    emit_all_test: emits_defs(14),
}, Arm64InstructionTestSpec {
    pattern: "^CM(GT|GE|EQ)$",
    op_match: match_ops(binary),
    arng_test: require_arngs(integer_val, DEFAULT_ARNGS),
    emit_all_test: emits_defs(14),
}, Arm64InstructionTestSpec {
    pattern: "^CM(GT|GE|EQ)$",
    op_match: match_ops(unary_with_imm),
    arng_test: require_arngs(integer_val, DEFAULT_ARNGS),
    emit_all_test: emits_defs(14),
}, Arm64InstructionTestSpec {
    pattern: "^CM(HI|HS|TST)$",
    op_match: require_ops(binary),
    arng_test: require_arngs(integer_val, DEFAULT_ARNGS),
    emit_all_test: emits_defs(14),
}, Arm64InstructionTestSpec {
    pattern: "^CM(LT|LE)$",
    op_match: require_ops(unary_with_imm),
    arng_test: require_arngs(integer_val, DEFAULT_ARNGS),
    emit_all_test: emits_defs(14),
}, Arm64InstructionTestSpec {
    pattern: "^FCM(GT|GE|EQ)$",
    op_match: match_ops(binary),
    arng_test: require_arngs(floating, DEFAULT_ARNGS),
    emit_all_test: emits_defs(3),
}, Arm64InstructionTestSpec {
    pattern: "^FCM(GT|GE|EQ)$",
    op_match: match_ops(unary_with_imm),
    arng_test: require_arngs(floating, DEFAULT_ARNGS),
    emit_all_test: emits_defs(3),
}, Arm64InstructionTestSpec {
    pattern: "^FCM(LT|LE)$",
    op_match: require_ops(unary_with_imm),
    arng_test: require_arngs(floating, DEFAULT_ARNGS),
    emit_all_test: emits_defs(3),
}, Arm64InstructionTestSpec {
    pattern: "^(BIT|BIF|BSL)$",
    op_match: match_ops(three_args_result_in_arg0),
    arng_test: require_arngs(bitwise, DEFAULT_ARNGS),
    emit_all_test: emits_defs(14),
}, Arm64InstructionTestSpec {
    pattern: "^BCAX$",
    op_match: match_ops(four_operands),
    arng_test: require_arngs(bitwise16_b, DEFAULT_ARNGS),
    emit_all_test: emits_defs(2),
}, Arm64InstructionTestSpec {
    pattern: "^EOR3$",
    op_match: match_ops(four_operands),
    arng_test: require_arngs(bitwise16_b, DEFAULT_ARNGS),
    emit_all_test: emits_defs(2),
}, Arm64InstructionTestSpec {
    pattern: "^RAX1$",
    op_match: match_ops(binary),
    arng_test: require_arngs(integer2_d, DEFAULT_ARNGS),
    emit_all_test: emits_defs(2),
}, Arm64InstructionTestSpec {
    pattern: "^XAR$",
    op_match: match_ops(binary_with_imm),
    arng_test: require_arngs(integer2_d, DEFAULT_ARNGS),
    emit_all_test: emits_defs(2),
}, Arm64InstructionTestSpec {
    pattern: "^DUP$",
    op_match: match_ops(elem_to_vreg),
    arng_test: require_arngs(all_arngs, DEFAULT_ARNGS),
    emit_all_test: emits_defs(17),
}, Arm64InstructionTestSpec {
    pattern: "^INS$",
    op_match: match_ops(insert_from_lane),
    arng_test: require_arngs(fullwidth, DEFAULT_ARNGS),
    emit_all_test: emits_defs(10),
}, Arm64InstructionTestSpec {
    pattern: "^INS$",
    op_match: match_ops(insert_from_g_reg),
    arng_test: require_arngs(fullwidth, DEFAULT_ARNGS),
    emit_all_test: emits_defs(10),
}, Arm64InstructionTestSpec {
    pattern: "^UMOV$",
    op_match: match_ops(elem_to_g_reg),
    arng_test: require_arngs(integer_val, DEFAULT_ARNGS),
    emit_all_test: emits_defs(14),
}, Arm64InstructionTestSpec {
    pattern: "^EXT$",
    op_match: require_ops(binary_with_imm),
    arng_test: require_arngs(integer_up_to8_bits, DEFAULT_ARNGS),
    emit_all_test: emits_defs(4),
}, Arm64InstructionTestSpec {
    pattern: "^TBL$",
    op_match: require_ops(binary),
    arng_test: require_arngs(integer_up_to8_bits, DEFAULT_ARNGS),
    emit_all_test: emits_defs(4),
}, Arm64InstructionTestSpec {
    pattern: "^TBX$",
    op_match: require_ops(three_args_result_in_arg0),
    arng_test: require_arngs(integer_up_to8_bits, DEFAULT_ARNGS),
    emit_all_test: emits_defs(4),
}, Arm64InstructionTestSpec {
    pattern: "^REV16$",
    op_match: require_ops(unary),
    arng_test: require_arngs(integer_up_to8_bits, DEFAULT_ARNGS),
    emit_all_test: emits_defs(4),
}, Arm64InstructionTestSpec {
    pattern: "^REV32$",
    op_match: require_ops(unary),
    arng_test: require_arngs(integer_up_to16_bits, DEFAULT_ARNGS),
    emit_all_test: emits_defs(8),
}, Arm64InstructionTestSpec {
    pattern: "^REV64$",
    op_match: require_ops(unary),
    arng_test: require_arngs(integer_up_to32_bits, DEFAULT_ARNGS),
    emit_all_test: emits_defs(12),
}, Arm64InstructionTestSpec {
    pattern: "^(ZIP[12]|UZP[12]|TRN[12])$",
    op_match: require_ops(binary),
    arng_test: require_arngs(integer_val, DEFAULT_ARNGS),
    emit_all_test: emits_defs(14),
}, Arm64InstructionTestSpec {
    pattern: "^(S|U)(MIN|MAX)P?$",
    op_match: require_ops(binary),
    arng_test: require_arngs(integer_up_to32_bits, DEFAULT_ARNGS),
    emit_all_test: emits_defs(12),
}, Arm64InstructionTestSpec {
    pattern: "^((S|U)(MIN|MAX)|ADD)V$",
    op_match: require_ops(unary),
    arng_test: require_arngs(addv_arngs, DEFAULT_ARNGS),
    emit_all_test: emits_defs(10),
}, Arm64InstructionTestSpec {
    pattern: "^F(MIN|MAX)(NM)?$",
    op_match: require_ops(binary),
    arng_test: require_arngs(floating, DEFAULT_ARNGS),
    emit_all_test: emits_defs(3),
}, Arm64InstructionTestSpec {
    pattern: "^F(MIN|MAX)(NM)?P$",
    op_match: match_ops(binary),
    arng_test: require_arngs(floating, DEFAULT_ARNGS),
    emit_all_test: emits_defs(3),
}, Arm64InstructionTestSpec {
    pattern: "^F(MIN|MAX)(NM)?V$",
    op_match: require_ops(unary),
    arng_test: require_arngs(float_s32, DEFAULT_ARNGS),
    emit_all_test: emits_defs(1),
}, Arm64InstructionTestSpec {
    pattern: "^(SQ)?(ABS|NEG)$",
    op_match: require_ops(unary),
    arng_test: require_arngs(integer_val, DEFAULT_ARNGS),
    emit_all_test: emits_defs(14),
}, Arm64InstructionTestSpec {
    pattern: "^F(ABS|NEG)$",
    op_match: require_ops(unary),
    arng_test: require_arngs(floating, DEFAULT_ARNGS),
    emit_all_test: emits_defs(3),
}, Arm64InstructionTestSpec {
    pattern: "^(S|U)SHL$",
    op_match: require_ops(binary),
    arng_test: require_arngs(integer_val, DEFAULT_ARNGS),
    emit_all_test: emits_defs(14),
}, Arm64InstructionTestSpec {
    pattern: "^(S|U)QSHL$",
    op_match: match_ops(binary),
    arng_test: require_arngs(integer_val, DEFAULT_ARNGS),
    emit_all_test: emits_defs(14),
}, Arm64InstructionTestSpec {
    pattern: "^(S|U)QSHL$",
    op_match: match_ops(unary_with_imm),
    arng_test: require_arngs(integer_val, DEFAULT_ARNGS),
    emit_all_test: emits_defs(14),
}, Arm64InstructionTestSpec {
    pattern: "^SHL$",
    op_match: require_ops(unary_with_imm),
    arng_test: require_arngs(integer_val, DEFAULT_ARNGS),
    emit_all_test: emits_defs(14),
}, Arm64InstructionTestSpec {
    pattern: "^(S|U)SHR$",
    op_match: require_ops(unary_with_imm),
    arng_test: require_arngs(integer_val, DEFAULT_ARNGS),
    emit_all_test: emits_defs(14),
}, Arm64InstructionTestSpec {
    pattern: "^(S|U)SRA$",
    op_match: require_ops(unary_with_imm_result_in_arg0),
    arng_test: require_arngs(integer_val, DEFAULT_ARNGS),
    emit_all_test: emits_defs(14),
}, Arm64InstructionTestSpec {
    pattern: "^(S|U)SHLL$",
    op_match: require_ops(unary_with_imm),
    arng_test: require_arngs(integer_up_to32_bits, LONG_ARNGS),
    emit_all_test: emits_defs(12),
}, Arm64InstructionTestSpec {
    pattern: "^SADALP$",
    op_match: match_ops(two_args_result_in_arg0),
    arng_test: require_arngs(integer_up_to32_bits, LONG_ARNGS),
    emit_all_test: emits_defs(12),
}, Arm64InstructionTestSpec {
    pattern: "^((S|U)ADDLP)$",
    op_match: require_ops(unary),
    arng_test: require_arngs(integer_up_to32_bits, LONG_ARNGS),
    emit_all_test: emits_defs(12),
}, Arm64InstructionTestSpec {
    pattern: "^(R?(ADD|SUB)HN)$",
    op_match: require_ops(binary),
    arng_test: require_arngs(integer_wide_only, NARROW_ARNGS),
    emit_all_test: emits_defs(6),
}, Arm64InstructionTestSpec {
    pattern: "^SHRN$",
    op_match: require_ops(unary_with_imm),
    arng_test: require_arngs(integer_wide_only, NARROW_ARNGS),
    emit_all_test: emits_defs(6),
}, Arm64InstructionTestSpec {
    pattern: "^(CLZ|CLS)$",
    op_match: require_ops(unary),
    arng_test: require_arngs(integer_up_to32_bits, DEFAULT_ARNGS),
    emit_all_test: emits_defs(12),
}, Arm64InstructionTestSpec {
    pattern: "^(CNT|RBIT)$",
    op_match: require_ops(unary),
    arng_test: require_arngs(integer_up_to8_bits, DEFAULT_ARNGS),
    emit_all_test: emits_defs(4),
}, Arm64InstructionTestSpec {
    pattern: "^(S|U)R?HADD$",
    op_match: match_ops(binary),
    arng_test: require_arngs(integer_up_to32_bits, DEFAULT_ARNGS),
    emit_all_test: emits_defs(12),
}, Arm64InstructionTestSpec {
    pattern: "^F(RINT(N|P|M|Z)?|SQRT)$",
    op_match: require_ops(unary),
    arng_test: require_arngs(floating, DEFAULT_ARNGS),
    emit_all_test: emits_defs(3),
}, Arm64InstructionTestSpec {
    pattern: "^FMUL$",
    op_match: match_ops(binary),
    arng_test: require_arngs(floating, DEFAULT_ARNGS),
    emit_all_test: emits_defs(3),
}, Arm64InstructionTestSpec {
    pattern: "^F(MLA|MLS)$",
    op_match: match_ops(three_args_result_in_arg0),
    arng_test: require_arngs(floating, DEFAULT_ARNGS),
    emit_all_test: emits_defs(3),
}, Arm64InstructionTestSpec {
    pattern: "^MUL$",
    op_match: match_ops(binary),
    arng_test: require_arngs(integer_up_to32_bits, DEFAULT_ARNGS),
    emit_all_test: emits_defs(12),
}, Arm64InstructionTestSpec {
    pattern: "^((S|U)MULL)$",
    op_match: match_ops(binary),
    arng_test: require_arngs(integer_up_to32_bits, LONG_ARNGS),
    emit_all_test: emits_defs(12),
}, Arm64InstructionTestSpec {
    pattern: "^(MLA|MLS)$",
    op_match: match_ops(three_args_result_in_arg0),
    arng_test: require_arngs(integer_up_to32_bits, DEFAULT_ARNGS),
    emit_all_test: emits_defs(12),
}, Arm64InstructionTestSpec {
    pattern: "^((S|U)Q)?XTN$",
    op_match: require_ops(unary),
    arng_test: require_arngs(integer_wide_only, NARROW_ARNGS),
    emit_all_test: emits_defs(6),
}, Arm64InstructionTestSpec {
    pattern: "^(S|U)XTL$",
    op_match: require_ops(unary),
    arng_test: require_arngs(integer_up_to32_bits, LONG_ARNGS),
    emit_all_test: emits_defs(12),
}, Arm64InstructionTestSpec {
    pattern: "^FCVT[NMPZ](S|U)$",
    op_match: match_ops(unary),
    arng_test: require_arngs(floating, DEFAULT_ARNGS),
    emit_all_test: emits_defs(3),
}, Arm64InstructionTestSpec {
    pattern: "^(S|U)CVTF$",
    op_match: match_ops(unary),
    arng_test: require_arngs(floating, DEFAULT_ARNGS),
    emit_all_test: emits_defs(3),
}, Arm64InstructionTestSpec {
    pattern: "^(S|U)ADDW$",
    op_match: require_ops(binary),
    arng_test: require_arngs(integer_wide_only, WIDE_ARNGS),
    emit_all_test: emits_defs(6),
}, Arm64InstructionTestSpec {
    pattern: "^(S|U)SUBW$",
    op_match: require_ops(binary),
    arng_test: require_arngs(integer_wide_only, WIDE_ARNGS),
    emit_all_test: emits_defs(6),
}, Arm64InstructionTestSpec {
    pattern: "^FCVTL$",
    op_match: require_ops(unary),
    arng_test: require_arngs(["float32:2S", "float32:4S"], LONG_ARNGS),
    emit_all_test: emits_defs(2),
}, Arm64InstructionTestSpec {
    pattern: "^USDOT$",
    op_match: match_ops(three_args_result_in_arg0),
    arng_test: require_arngs(integer32_and8_bits, UNSUPPORTED_ARNGS),
    emit_all_test: emits_defs(0),
}, Arm64InstructionTestSpec {
    pattern: "^PMULL$",
    op_match: match_ops(binary),
    arng_test: require_arngs(polynomial_arrngs, LONG_ARNGS),
    emit_all_test: emits_defs(8),
}]

export function test_arm64_instructions(mutable t: &testing::T) {
    if *arm64_path == "" {
        t.common.skip("ARM64 path not specified, use -arm64Path flag")
    }
    let (instructions, err) = parse_instructions(*arm64_path)
    if err != nil {
        t.common.fatalf("ParseInstructions failed: %v", err)
    }
    t.common.logf("parsed %d ARM64 instructions", instructions.length())
    for spec in arm64_instruction_tests {
        let (mutable regex, err) = regexp::compile(spec.pattern)
        require_equal(t, nil as Error, err)
        t.run(spec.pattern, function(mutable t: &testing::T) {
            let mutable instr_count: integer = 0
            let mutable matches: [&Instruction] = nil
            for instr in instructions {
                if regex.match_string(instr.mnemonic()) {
                    instr_count += 1
                    if spec.op_match(t, instr) {
                        matches = matches.appending(instr)
                    }
                }
            }
            require_equal(t, true, matches.length() > 0)
            t.common.logf("🔍 pattern %s: %d instructions, %d matched", spec.pattern, instr_count, matches.length())
            for instr in matches {
                t.run(instr.mnemonic(), function(mutable t: &testing::T) {
                    require_equal(t, "advsimd", instr.instr_class())
                    t.run("Arrangements", function(t: &testing::T) {
                        spec.arng_test(t, instr)
                    })
                    t.run("EmitAll", function(t: &testing::T) {
                        spec.emit_all_test(t, instr)
                    })
                })
            }
        })
    }
}

export function test_main(mutable m: &testing::M) {
    flag::parse()
    os::exit(m.run())
}
