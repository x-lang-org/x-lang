// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/simd/archsimd/_gen/simdgen/arm64/operands_test.go
module arm64

import testing

// test_operand_parsing tests operand parsing phases: tokenizeTemplate, classifyTokens, and buildOperandList.
export function test_operand_parsing(mutable t: &testing::T) {
    let tests: [struct { name: string, template: string, result_in_arg0: boolean, want_token_text: [string], want_types: [OperandType], want_is_dest: [boolean], want_count: integer, want_classes: [string], want_roles: [string], want_list_nums: [integer] }] = [struct { name: string, template: string, result_in_arg0: boolean, want_token_text: [string], want_types: [OperandType], want_is_dest: [boolean], want_count: integer, want_classes: [string], want_roles: [string], want_list_nums: [integer] } {
        name: "ADD simple binary - from add_advsimd.xml",
        template: "ADD  <Vd>.<T>, <Vn>.<T>, <Vm>.<T>",
        result_in_arg0: false,
        want_token_text: ["<Vd>.<T>", "<Vn>.<T>", "<Vm>.<T>"],
        want_types: [OPERAND_V_REG, OPERAND_V_REG, OPERAND_V_REG],
        want_is_dest: [true, false, false],
        want_count: 3,
        want_classes: ["vreg", "vreg", "vreg"],
        want_roles: ["destination", "op0", "op1"],
        want_list_nums: [-1, -1, -1],
    }, struct { name: string, template: string, result_in_arg0: boolean, want_token_text: [string], want_types: [OperandType], want_is_dest: [boolean], want_count: integer, want_classes: [string], want_roles: [string], want_list_nums: [integer] } {
        name: "TBL with list operand - from tbl_advsimd.xml",
        template: "TBL  <Vd>.8B, { <Vn>.16B, <Vn+1>.16B }, <Vm>.8B",
        result_in_arg0: false,
        want_token_text: ["<Vd>.8B", "{ <Vn>.16B, <Vn+1>.16B }", "<Vm>.8B"],
        want_types: [OPERAND_V_REG, OPERAND_LIST, OPERAND_V_REG],
        want_is_dest: [true, false, false],
        want_count: 3,
        want_classes: ["vreg", "vreg", "vreg"],
        want_roles: ["destination", "op0", "op1"],
        want_list_nums: [-1, 0, -1],
    }, struct { name: string, template: string, result_in_arg0: boolean, want_token_text: [string], want_types: [OperandType], want_is_dest: [boolean], want_count: integer, want_classes: [string], want_roles: [string], want_list_nums: [integer] } {
        name: "MOVI with optional LSL modifier - from movi_advsimd.xml",
        template: "MOVI  <Vd>.4S, #<imm8>{, LSL #<amount>}",
        result_in_arg0: false,
        want_token_text: ["<Vd>.4S", "#<imm8>{, LSL #<amount>}"],
        want_types: [OPERAND_V_REG, OPERAND_IMM],
        want_is_dest: [true, false],
        want_count: 2,
        want_classes: ["vreg", "immediate"],
        want_roles: ["destination", "imm8"],
        want_list_nums: [-1, -1],
    }, struct { name: string, template: string, result_in_arg0: boolean, want_token_text: [string], want_types: [OperandType], want_is_dest: [boolean], want_count: integer, want_classes: [string], want_roles: [string], want_list_nums: [integer] } {
        name: "BIC with optional LSL modifier - from bic_advsimd_imm.xml",
        template: "BIC  <Vd>.2S, #<imm8>{, LSL #<amount>}",
        result_in_arg0: false,
        want_token_text: ["<Vd>.2S", "#<imm8>{, LSL #<amount>}"],
        want_types: [OPERAND_V_REG, OPERAND_IMM],
        want_is_dest: [true, false],
        want_count: 2,
        want_classes: ["vreg", "immediate"],
        want_roles: ["destination", "imm8"],
        want_list_nums: [-1, -1],
    }, struct { name: string, template: string, result_in_arg0: boolean, want_token_text: [string], want_types: [OperandType], want_is_dest: [boolean], want_count: integer, want_classes: [string], want_roles: [string], want_list_nums: [integer] } {
        name: "INS element to element - from ins_advsimd_elt.xml",
        template: "INS  <Vd>.4S[<index1>], <Vn>.4S[<index2>]",
        result_in_arg0: true,
        want_token_text: ["<Vd>.4S[<index1>]", "<Vn>.4S[<index2>]"],
        want_types: [OPERAND_V_ELEM, OPERAND_V_ELEM],
        want_is_dest: [true, false],
        want_count: 5,
        want_classes: ["vreg", "immediate", "immediate", "vreg", "vreg"],
        want_roles: ["destination", "destination_i", "op0_i", "original", "op0"],
        want_list_nums: [-1, -1, -1, -1, -1],
    }, struct { name: string, template: string, result_in_arg0: boolean, want_token_text: [string], want_types: [OperandType], want_is_dest: [boolean], want_count: integer, want_classes: [string], want_roles: [string], want_list_nums: [integer] } {
        name: "INS general register to element - from ins_advsimd_gen.xml",
        template: "INS  <Vd>.4S[<index1>], <Wn>",
        result_in_arg0: false,
        want_token_text: ["<Vd>.4S[<index1>]", "<Wn>"],
        want_types: [OPERAND_V_ELEM, OPERAND_G_REG],
        want_is_dest: [true, false],
        want_count: 4,
        want_classes: ["vreg", "immediate", "vreg", "greg"],
        want_roles: ["destination", "destination_i", "original", "op0"],
        want_list_nums: [-1, -1, -1, -1],
    }, struct { name: string, template: string, result_in_arg0: boolean, want_token_text: [string], want_types: [OperandType], want_is_dest: [boolean], want_count: integer, want_classes: [string], want_roles: [string], want_list_nums: [integer] } {
        name: "UMOV to general register - from umov_advsimd.xml",
        template: "UMOV  <Wd>, <Vn>.4S[<index>]",
        result_in_arg0: false,
        want_token_text: ["<Wd>", "<Vn>.4S[<index>]"],
        want_types: [OPERAND_G_REG, OPERAND_V_ELEM],
        want_is_dest: [true, false],
        want_count: 3,
        want_classes: ["greg", "immediate", "vreg"],
        want_roles: ["destination", "op0_i", "op0"],
        want_list_nums: [-1, -1, -1],
    }, struct { name: string, template: string, result_in_arg0: boolean, want_token_text: [string], want_types: [OperandType], want_is_dest: [boolean], want_count: integer, want_classes: [string], want_roles: [string], want_list_nums: [integer] } {
        name: "SHL immediate - from shl_advsimd.xml",
        template: "SHL  <Vd>.<T>, <Vn>.<T>, #<shift>",
        result_in_arg0: false,
        want_token_text: ["<Vd>.<T>", "<Vn>.<T>", "#<shift>"],
        want_types: [OPERAND_V_REG, OPERAND_V_REG, OPERAND_IMM],
        want_is_dest: [true, false, false],
        want_count: 3,
        want_classes: ["vreg", "immediate", "vreg"],
        want_roles: ["destination", "shift", "op0"],
        want_list_nums: [-1, -1, -1],
    }, struct { name: string, template: string, result_in_arg0: boolean, want_token_text: [string], want_types: [OperandType], want_is_dest: [boolean], want_count: integer, want_classes: [string], want_roles: [string], want_list_nums: [integer] } {
        name: "TBX with list (with resultInArg0) - from tbx_advsimd.xml",
        template: "TBX  <Vd>.8B, { <Vn>.16B, <Vn+1>.16B }, <Vm>.8B",
        result_in_arg0: true,
        want_token_text: ["<Vd>.8B", "{ <Vn>.16B, <Vn+1>.16B }", "<Vm>.8B"],
        want_types: [OPERAND_V_REG, OPERAND_LIST, OPERAND_V_REG],
        want_is_dest: [true, false, false],
        want_count: 4,
        want_classes: ["vreg", "vreg", "vreg", "vreg"],
        want_roles: ["destination", "original", "op0", "op1"],
        want_list_nums: [-1, -1, 0, -1],
    }]
    for tt in tests {
        t.run(tt.name, function(t: &testing::T) {
            let tokens = tokenize_template(tt.template)
            if not require_equal(t, tt.want_token_text.length(), tokens.length()) {
                return
            }
            for i in 0..<tokens.length() {
                require_equal(t, tt.want_token_text[i], tokens[i].text)
                require_equal(t, i, tokens[i].asm_pos)
            }
            let parsed = classify_tokens(tokens)
            if not require_equal(t, tt.want_types.length(), parsed.length()) {
                return
            }
            for i in 0..<parsed.length() {
                require_equal(t, tt.want_types[i], parsed[i].operand_type)
                require_equal(t, tt.want_is_dest[i], parsed[i].is_destination)
            }
            let operands = build_operand_list(parsed, tt.result_in_arg0)
            if not require_equal(t, tt.want_count, operands.length()) {
                return
            }
            for i in 0..<operands.length() {
                require_equal(t, tt.want_classes[i], operands[i].class)
                require_equal(t, tt.want_roles[i], operands[i].role)
                require_equal(t, tt.want_list_nums[i], operands[i].list_number)
            }
        })
    }
}

// test_operand_instantiate_bits tests that Instantiate sets Bits correctly for INS greg operands.
export function test_operand_instantiate_bits(mutable t: &testing::T) {
    let tests: [struct { name: string, mnemonic: string, arrangement: Arrangement, want_bits: integer }] = [struct { name: string, mnemonic: string, arrangement: Arrangement, want_bits: integer } {
        name: "INS 16B element - 8-bit greg",
        mnemonic: "INS",
        arrangement: Arrangement { arrangement: "16B", bits: 128, elem_bits: 8, lanes: 16, base_type: "uint" },
        want_bits: 8,
    }, struct { name: string, mnemonic: string, arrangement: Arrangement, want_bits: integer } {
        name: "INS 8H element - 16-bit greg",
        mnemonic: "INS",
        arrangement: Arrangement { arrangement: "8H", bits: 128, elem_bits: 16, lanes: 8, base_type: "uint" },
        want_bits: 16,
    }, struct { name: string, mnemonic: string, arrangement: Arrangement, want_bits: integer } {
        name: "INS 4S element - 32-bit greg",
        mnemonic: "INS",
        arrangement: Arrangement { arrangement: "4S", bits: 128, elem_bits: 32, lanes: 4, base_type: "uint" },
        want_bits: 32,
    }, struct { name: string, mnemonic: string, arrangement: Arrangement, want_bits: integer } {
        name: "INS 2D element - 64-bit greg",
        mnemonic: "INS",
        arrangement: Arrangement { arrangement: "2D", bits: 128, elem_bits: 64, lanes: 2, base_type: "uint" },
        want_bits: 64,
    }]
    for tt in tests {
        t.run(tt.name, function(t: &testing::T) {
            let mutable op = &Operand { type: OPERAND_G_REG, class: "greg", role: "op0", list_number: -1 }
            op.instantiate(tt.arrangement, DEFAULT_ARNGS, 1, tt.mnemonic)
            require_equal(t, tt.want_bits, op.bits)
        })
    }
}
