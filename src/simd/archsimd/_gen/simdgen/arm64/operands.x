// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/simd/archsimd/_gen/simdgen/arm64/operands.go
module arm64

import fmt
import strings

// OperandType defines the type of an operand for ARM64 instruction generation.
export type OperandType = integer

export const OPERAND_V_REG: OperandType = 0

export const OPERAND_G_REG: OperandType = 1

export const OPERAND_IMM: OperandType = 2

export const OPERAND_V_ELEM: OperandType = 3

export const OPERAND_LIST: OperandType = 4

export function (t: OperandType).string() -> string {
    when t is {
        OPERAND_V_REG => {
            return "VReg"
        }
        OPERAND_G_REG => {
            return "GReg"
        }
        OPERAND_IMM => {
            return "Imm"
        }
        OPERAND_V_ELEM => {
            return "VElem"
        }
        OPERAND_LIST => {
            return "List"
        }
        _ => {
            return "Unknown"
        }
    }
}

// Operand represents an arm64 instruction operand instantiated for concrete arrangement.
export struct Operand {
    export type: OperandType,
    export class: string,
    export base_type: string,
    export elem_bits: integer,
    export bits: integer,
    export lanes: integer,
    export imm_max: integer,
    export role: string,
    export list_number: integer,
    export asm_pos: integer,
}

// Token represents a raw operand string from the assembly template.
struct Token {
    text: string,
    asm_pos: integer,
}

// ParsedOperand represents a classified but not lowered operand.
struct ParsedOperand {
    token: Token,
    operand_type: OperandType,
    is_destination: boolean,
    imm_name: string,
    imm_max: integer,
}

// Operand.instantiate updates the operand's type information based on the given arrangement and instruction mnemonic.
// This is used when generating instruction definitions for specific vector arrangements.
function (mutable op: &Operand).instantiate(arrangement: Arrangement, ashape: ArngShape, vreg_pos: integer, mnemonic: string) {
    when op.type is {
        OPERAND_V_REG => {
            when {
                ashape == NARROW_ARNGS and vreg_pos == 0 => {
                    op.elem_bits = arrangement.elem_bits / 2
                    op.bits = arrangement.bits
                    op.lanes = arrangement.bits / (arrangement.elem_bits / 2)
                }
                ashape == LONG_ARNGS and vreg_pos == 0 => {
                    op.elem_bits = arrangement.elem_bits * 2
                    op.bits = arrangement.bits * 2
                    if op.bits > 128 {
                        op.bits = 128
                    }
                    op.lanes = arrangement.bits / op.elem_bits
                }
                ashape == WIDE_ARNGS and vreg_pos == 2 => {
                    op.elem_bits = arrangement.elem_bits / 2
                    op.bits = arrangement.bits
                    op.lanes = arrangement.bits / op.elem_bits
                }
                _ => {
                    op.elem_bits = arrangement.elem_bits
                    op.bits = arrangement.bits
                    op.lanes = arrangement.lanes
                }
            }
            op.base_type = arrangement.base_type
        }
        OPERAND_IMM => {
            if op.imm_max == -1 {
                if strings::has_suffix(op.role, "_i") {
                    op.imm_max = arrangement.lanes - 1
                } else if mnemonic == "EXT" {
                    op.imm_max = arrangement.bits / 8 - 1
                } else if ashape == NARROW_ARNGS {
                    op.imm_max = arrangement.elem_bits / 2 - 1
                } else {
                    op.imm_max = arrangement.elem_bits - 1
                }
            }
        }
        OPERAND_G_REG => {
            op.base_type = arrangement.base_type
            if mnemonic == "UMOV" {
                if arrangement.arrangement == "2D" {
                    op.bits = 64
                } else {
                    op.bits = 32
                }
            }
            if mnemonic == "INS" {
                op.bits = arrangement.elem_bits
            }
        }
        OPERAND_V_ELEM | OPERAND_LIST => {
            panic("expected this operand type to be early-lowered")
        }
    }
}

// Instruction.operands extracts operand information from the assembly template.
function (mutable instruction: &Instruction).operands(asm_template: string) -> [Operand] {
    let tokens = tokenize_template(asm_template)
    let parsed = classify_tokens(tokens)
    return build_operand_list(parsed, instruction.result_in_arg0())
}

// tokenize_template parses an assembly template string into a list of operand tokens.
// It handles:
// - Stripping the mnemonic from the first operand
// - Register list operands like "{ <Vn>.16B, <Vn+1>.16B }" (preserves internal commas)
// - Optional modifiers like "{, LSL #<amount>}" (merged with previous operand)
function tokenize_template(mutable template: string) -> [Token] {
    template = strip_mnemonic(template)
    let parts = strings::split(template, ",")
    let mutable tokens: [Token] = nil
    let mutable list_buf = strings::Builder {}
    let mutable in_list: boolean = false
    for part in parts {
        part = strings::trim_space(part)
        if part == "" {
            continue
        }
        if is_list_start(part) {
            in_list = true
            list_buf.write_string(part)
            if strings::contains(part, "}") {
                tokens = tokens.appending(Token { text: list_buf.string(), asm_pos: tokens.length() })
                list_buf.reset()
                in_list = false
            }
            continue
        }
        if in_list {
            list_buf.write_string(", ")
            list_buf.write_string(part)
            if strings::has_suffix(part, "}") {
                tokens = tokens.appending(Token { text: list_buf.string(), asm_pos: tokens.length() })
                list_buf.reset()
                in_list = false
            }
            continue
        }
        if should_merge_with_previous(part, tokens) {
            tokens[tokens.length() - 1].text += ", " + part
            continue
        }
        tokens = tokens.appending(Token { text: part, asm_pos: tokens.length() })
    }
    return tokens
}

// strip_mnemonic removes the instruction mnemonic from the template string.
// For example, "ADD  <Vd>.<T>, <Vn>.<T>, <Vm>.<T>" becomes "<Vd>.<T>, <Vn>.<T>, <Vm>.<T>".
function strip_mnemonic(template: string) -> string {
    {
        let idx = strings::index(template, " ")
        if idx >= 0 {
            return strings::trim_space(template[idx + 1..])
        }
    }
    return template
}

// is_list_start checks if a part is the start of a register list operand.
// Register lists start with "{" and contain a vector register like "<V".
function is_list_start(part: string) -> boolean {
    return strings::has_prefix(part, "{") and strings::contains(part, "<V")
}

// should_merge_with_previous determines if the current part should be merged with the previous token.
// This happens for optional modifiers like "{, LSL #<amount>}" that follow an operand.
function should_merge_with_previous(part: string, tokens: [Token]) -> boolean {
    if tokens.length() == 0 {
        return false
    }
    return strings::has_prefix(part, "{") or strings::has_suffix(tokens[tokens.length() - 1].text, "{")
}

// classify_tokens analyzes each token and determines its operand type and role.
// It returns a slice of parsedOperand with type information and metadata.
function classify_tokens(tokens: [Token]) -> [ParsedOperand] {
    let mutable parsed = ([ParsedOperand])::with_length(tokens.length())
    for (i, tok) in tokens {
        let (op_type, is_dest, imm_name, imm_max) = analyze_operand(tok.text)
        parsed[i] = ParsedOperand { token: tok, operand_type: op_type, is_destination: is_dest, imm_name: imm_name, imm_max: imm_max }
    }
    return parsed
}

// build_operand_list constructs the final ordered list of operands from parsed operands.
// It lowers compound operands (VElem, List) and orders them as: outputs + immediates + [original] + inputs.
function build_operand_list(parsed: [ParsedOperand], mutable result_in_arg0: boolean) -> [Operand] {
    let mutable outs: [Operand] = nil
    let mutable ins: [Operand] = nil
    let mutable imms: [Operand] = nil
    let mutable input_count = 0
    for p in parsed {
        when p.operand_type is {
            OPERAND_V_ELEM => {
                let (idx, reg) = lower_v_elem(p, &input_count)
                imms = imms.appending(idx)
                if p.is_destination {
                    outs = outs.appending(reg)
                    result_in_arg0 = true
                } else {
                    ins = ins.appending(reg)
                }
            }
            OPERAND_LIST => {
                ins = ins.appending(lower_list(p, input_count))
                input_count += 1
            }
            OPERAND_IMM => {
                imms = imms.appending(make_imm(p, input_count))
                input_count += 1
            }
            OPERAND_V_REG | OPERAND_G_REG => {
                let op = make_reg(p, p.operand_type, input_count)
                if p.is_destination {
                    outs = outs.appending(op)
                } else {
                    ins = ins.appending(op)
                    input_count += 1
                }
            }
        }
    }
    let mutable result = outs.extend(imms)
    if result_in_arg0 and outs.length() > 0 {
        let mutable original = outs[0]
        original.role = "original"
        result = result.appending(original)
    }
    return result.extend(ins)
}

// lower_v_elem expands a vector element operand into an index immediate and a vector register.
// For destination elements, both get AsmPos=0. For source elements, they share the original AsmPos.
function lower_v_elem(p: ParsedOperand, mutable input_count: &integer) -> (Operand, Operand) {
    let mutable idx = Operand {}
    let mutable reg = Operand {}
    if p.is_destination {
        idx = Operand { type: OPERAND_IMM, class: "immediate", role: "destination_i", asm_pos: 0, list_number: -1, imm_max: -1 }
        reg = Operand { type: OPERAND_V_REG, class: "vreg", role: "destination", asm_pos: 0, list_number: -1 }
    } else {
        let role = input_role(*input_count)
        idx = Operand {
            type: OPERAND_IMM,
            class: "immediate",
            role: role + "_i",
            asm_pos: p.token.asm_pos,
            list_number: -1,
            imm_max: -1,
        }
        reg = Operand { type: OPERAND_V_REG, class: "vreg", role: role, asm_pos: p.token.asm_pos, list_number: -1 }
        *input_count += 1
    }
    return (idx, reg)
}

// lower_list expands a list operand into a vector register with ListNumber=0.
function lower_list(p: ParsedOperand, input_count: integer) -> Operand {
    return Operand { type: OPERAND_V_REG, class: "vreg", role: input_role(input_count), asm_pos: p.token.asm_pos, list_number: 0 }
}

// make_imm creates an immediate operand from a parsed operand.
function make_imm(p: ParsedOperand, input_count: integer) -> Operand {
    return Operand {
        type: OPERAND_IMM,
        class: "immediate",
        role: p.imm_name,
        asm_pos: p.token.asm_pos,
        list_number: -1,
        imm_max: p.imm_max,
    }
}

// make_reg creates a register operand (vector or general) from a parsed operand.
function make_reg(p: ParsedOperand, op_type: OperandType, input_count: integer) -> Operand {
    let mutable class_val = "vreg"
    if op_type == OPERAND_G_REG {
        class_val = "greg"
    }
    let mutable role = "destination"
    if not p.is_destination {
        role = input_role(input_count)
    }
    return Operand { type: op_type, class: class_val, role: role, asm_pos: p.token.asm_pos, list_number: -1 }
}

// input_role generates a role name for an input operand at the given index: "op0", "op1", "op2", etc.
// TODO: consider extracting these names from ARM64 register suffixes in templates.
function input_role(index: integer) -> string {
    return fmt::sprintf("op%d", index)
}

// extract_immediate_info extracts immediate name and immMax value from immediate operand strings.
function extract_immediate_info(operand_str: string) -> (string, integer) {
    if strings::contains(operand_str, "#<") {
        let start = strings::index(operand_str, "#<") + 2
        let end = strings::index(operand_str[start..], ">")
        if end >= 0 {
            let immediate_name = operand_str[start..<start + end]
            return (immediate_name, -1)
        }
        return ("immediate", -1)
    }
    if strings::contains(operand_str, "#0") {
        return ("immzero", 0)
    }
    return ("", 0)
}

// detect_operand_type determines the basic operand type (VReg, GReg, Imm) based on its string pattern.
function detect_operand_type(operand_str: string) -> OperandType {
    when {
        strings::has_prefix(operand_str, "<V") => {
            return OPERAND_V_REG
        }
        strings::has_prefix(operand_str, "<W") or strings::has_prefix(operand_str, "<X") or strings::has_prefix(operand_str, "<R") => {
            return OPERAND_G_REG
        }
        strings::contains(operand_str, "#<") or strings::contains(operand_str, "#0") => {
            return OPERAND_IMM
        }
        _ => {
            return OPERAND_V_REG
        }
    }
}

// analyze_operand analyzes an operand string and returns the operand type, whether it's a destination, and the immediate name and immMax (if any).
function analyze_operand(operand_str: string) -> (OperandType, boolean, string, integer) {
    let op_type = detect_operand_type(operand_str)
    let is_destination = strings::contains(operand_str, "d>")
    when op_type is {
        OPERAND_V_REG => {
            if strings::has_prefix(operand_str, "{") and strings::has_suffix(operand_str, "}") {
                return (OPERAND_LIST, false, "", 0)
            }
            if strings::contains(operand_str, "[<index") {
                return (OPERAND_V_ELEM, is_destination, "", 0)
            }
        }
        OPERAND_IMM => {
            let (immediate_name, imm_max) = extract_immediate_info(operand_str)
            return (op_type, false, immediate_name, imm_max)
        }
    }
    return (op_type, is_destination, "", 0)
}
