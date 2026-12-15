// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/simd/archsimd/_gen/simdgen/arm64/instruction.x
module arm64

import fmt
import regexp
import sort
import strconv
import strings
import "golang.org/x/arch/arm64/instgen/xmlspec"

let mutable result_in_arg0_re = regexp::must_compile("= V\\{[^}]*\\}\\(d\\)")

let mutable float_pattern_re = regexp::must_compile("-?(?:half|single|double)")

let mutable fixed_arrangement_re = regexp::must_compile("\\.(\\d+[BHSD])")

let mutable arng_symbol_re = regexp::must_compile("\\.<(T[a-z]*)>")

// Instruction represents a parsed ARM64 instruction with domain logic
export struct Instruction {
    export instruction: xmlspec::Instruction,
    arrangements_cache: [Arrangement],
    mnemonic_cache: string,
    arng_shape_field: ArngShape,
}

// BaseTypeSet allows to specify the type set of values independent of arrangement's size, e.g.:
// - Float (instruction used for floating point values in lanes),
// - Uint (instruction used only for unsigned integer values in lanes with any arrangement),
// - Float|Int|Uint (e.g. VMOV V1.S[i], V0.S[j]: copy i-th lane from src vreg to j-th lane of dst vreg: basically don't care about base type).
export type BaseTypeSet = integer

export const BASE_TYPE_INT = 1

export const BASE_TYPE_UINT = 2

export const BASE_TYPE_FLOAT = 4

export function (t: BaseTypeSet).string() -> string {
    when t is {
        BASE_TYPE_INT => {
            return "int"
        }
        BASE_TYPE_UINT => {
            return "uint"
        }
        BASE_TYPE_FLOAT => {
            return "float"
        }
        _ => {
            return ""
        }
    }
}

// Template defines operand templates for instruction which get instantiated for each arrangement.
struct Template {
    operands: [Operand],
    instruction: &Instruction,
}

// Arrangement defines the properties of a vector arrangement.
export struct Arrangement {
    arrangement: string,
    base_type: string,
    elem_bits: integer,
    bits: integer,
    lanes: integer,
}

// ArngShape makes certain vreg operands half or double bits wide.
export type ArngShape = integer

export const DEFAULT_ARNGS: ArngShape = 0

export const NARROW_ARNGS: ArngShape = 1

export const LONG_ARNGS: ArngShape = 2

export const WIDE_ARNGS: ArngShape = 3

export const UNSUPPORTED_ARNGS: ArngShape = 4

// Instruction.extract_doc_var searches for a docvar by key in the instruction's docvars
function (instruction: &Instruction).extract_doc_var(key: string) -> string {
    for (_, doc_var) in instruction.doc_vars {
        if doc_var.key == key {
            return doc_var.value
        }
    }
    return ""
}

// Instruction.mnemonic extracts the mnemonic from docvars
export function (mutable instruction: &Instruction).mnemonic() -> string {
    if instruction.mnemonic_cache != "" {
        return instruction.mnemonic_cache
    }
    let mutable mnemonic: string = ""
    if instruction.is_alias() {
        mnemonic = instruction.extract_doc_var("alias_mnemonic")
    } else {
        mnemonic = instruction.extract_doc_var("mnemonic")
    }
    instruction.mnemonic_cache = mnemonic
    return mnemonic
}

// Instruction.bitwise returns true if the instruction is a bitwise operation
// by detecting "Bitwise " prefix in the brief description
export function (mutable instruction: &Instruction).bitwise() -> boolean {
    let brief = instruction.brief()
    return strings::has_prefix(brief, "Bitwise ")
}

// Instruction.instr_class returns the instruction Class from docvars
export function (mutable instruction: &Instruction).instr_class() -> string {
    return instruction.extract_doc_var("instr-class")
}

// Instruction.result_in_arg0 determines if result shares register with first argument.
// This occurs when the destination register is also read as an input operand.
export function (mutable instruction: &Instruction).result_in_arg0() -> boolean {
    let mnemonic = instruction.mnemonic()
    if mnemonic == "TBX" {
        return true
    }
    for (_, ps_section) in instruction.ps_sections {
        for (_, ps) in ps_section.ps {
            for (_, pstext) in ps.ps_text {
                if result_in_arg0_re.match_string(pstext) {
                    return true
                }
            }
        }
    }
    return false
}

// Instruction.is_alias returns true if this instruction is an alias of another instruction
export function (instruction: &Instruction).is_alias() -> boolean {
    return instruction.type == "alias"
}

// Instruction.base_type_set determines if an instruction operates on integers or floats
export function (mutable instruction: &Instruction).base_type_set() -> BaseTypeSet {
    let mnemonic = instruction.mnemonic()
    if mnemonic == "DUP" or mnemonic == "INS" {
        return BASE_TYPE_INT | BASE_TYPE_UINT | BASE_TYPE_FLOAT
    }
    for (_, doc_var) in instruction.doc_vars {
        if float_pattern_re.match_string(doc_var.value) {
            return BASE_TYPE_FLOAT
        }
    }
    for (_, class_val) in instruction.classes.iclass {
        for (_, doc_var) in class_val.doc_vars {
            if float_pattern_re.match_string(doc_var.value) {
                return BASE_TYPE_FLOAT
            }
        }
    }
    return BASE_TYPE_INT | BASE_TYPE_UINT
}

// Instruction.extract_umov_arrangements handles special case for UMOV instruction
// UMOV has specific arrangements based on element size and vector register size
function (instruction: &Instruction).extract_umov_arrangements() -> [string] {
    let mutable arrangements: [string] = nil
    let mutable has32_bit: boolean = false
    let mutable has64_bit: boolean = false
    if instruction.classes.iclass.length() > 0 and instruction.classes.iclass[0].encodings.length() > 0 {
        for (_, encoding) in instruction.classes.iclass[0].encodings {
            let asm_template = asm_template_to_string(encoding.asm_template)
            if strings::contains(asm_template, "<Wd>") {
                has32_bit = true
            }
            if strings::contains(asm_template, "<Xd>") {
                has64_bit = true
            }
        }
    }
    if has32_bit {
        arrangements = arrangements.appending_all(["8B", "4H", "2S"])
    }
    if has64_bit {
        arrangements = arrangements.appending_all(["16B", "8H", "4S", "2D"])
    }
    return arrangements
}

// Instruction.arrangements collects valid arrangement/type specifiers for the instruction
export function (mutable instruction: &Instruction).arrangements() -> ([Arrangement], ArngShape) {
    if instruction.arrangements_cache != nil {
        return (instruction.arrangements_cache, instruction.arng_shape_field)
    }
    let base_type_set = instruction.base_type_set()
    let (string_arrangements, ashape) = instruction.arrangement_strings()
    let bitwise = instruction.bitwise()
    let mutable arrangements: [Arrangement] = nil
    {
        let mutable ty = BASE_TYPE_INT as BaseTypeSet
        while ty <= BASE_TYPE_FLOAT {
            if ty & base_type_set == 0 {
                ty <<= 1
                continue
            }
            for arr_str in string_arrangements {
                let (elem_bits, bits, lanes) = parse_arrangement(arr_str)
                if elem_bits == 0 {
                    continue
                }
                if ty == BASE_TYPE_FLOAT and elem_bits != 32 and elem_bits != 64 {
                    continue
                }
                let mutable max_elem_bits = elem_bits
                if bitwise {
                    max_elem_bits = bits >> 1
                }
                let mutable l = lanes
                {
                    let mutable e = elem_bits
                    while e <= max_elem_bits {
                        arrangements = arrangements.appending(Arrangement { arrangement: arr_str, base_type: ty.string(), elem_bits: e, bits: bits, lanes: l })
                        l = l >> 1
                        e = e * 2
                    }
                }
            }
            ty <<= 1
        }
    }
    instruction.arrangements_cache = arrangements
    instruction.arng_shape_field = ashape
    return (arrangements, ashape)
}

// Instruction.extract_fixed_arrangements extracts hardcoded arrangements from asmtemplate
// (e.g., AESE with ".16B"). For instructions with variable arrangements
// (e.g., ADD with "<T>"), returns empty slice.
function (instruction: &Instruction).extract_fixed_arrangements() -> [string] {
    let mutable arrangements: [string] = nil
    for (_, class_val) in instruction.classes.iclass {
        for (_, encoding) in class_val.encodings {
            let mutable template_str: string = ""
            for (_, content) in encoding.asm_template.text_a {
                if content.link == "sa_t" or content.link == "sa_ta" {
                    return ([string])::with_length(0)
                }
                template_str += content.value
            }
            let matches = fixed_arrangement_re.find_all_string_submatch(template_str, -1)
            for match in matches {
                if match.length() > 1 {
                    let arrangement = match[1]
                    if arrangement != "" {
                        let (_, bits, _) = parse_arrangement(arrangement)
                        if bits >= 64 {
                            arrangements = arrangements.appending(arrangement)
                        }
                    }
                }
            }
        }
    }
    return remove_duplicates(arrangements)
}

// Instruction.arrangement_symbols extracts arrangement symbols from the first encoding
// that has arrangements in its assembly template.
// Variable symbols (e.g., T, Ta, Tb) appear as <T>, <Ta>, <Tb> in templates.
// Hardcoded arrangements (e.g., 16B, 2D) appear as .16B, .2D in templates.
// Returns nil if no arrangements are found at all.
// Returns single-element (e.g., ["T"] or ["16B"]) for uniform/fixed instructions.
// Returns multiple elements (e.g., ["Ta","Tb"] or ["Ta","2D"]) for non-uniform
// instructions where operand widths differ.
function (instruction: &Instruction).arrangement_symbols() -> [string] {
    for (_, class_val) in instruction.classes.iclass {
        for (_, encoding) in class_val.encodings {
            let template_str = asm_template_to_string(encoding.asm_template)
            if not strings::contains(template_str, ">.") {
                continue
            }
            let mutable seen = ({string: boolean})::new()
            let mutable symbols: [string] = nil
            for m in arng_symbol_re.find_all_string_submatch(template_str, -1) {
                let sym = m[1]
                if not seen[sym] {
                    seen[sym] = true
                    symbols = symbols.appending(sym)
                }
            }
            for m in fixed_arrangement_re.find_all_string_submatch(template_str, -1) {
                let arr = m[1]
                if not seen[arr] {
                    seen[arr] = true
                    symbols = symbols.appending(arr)
                }
            }
            if symbols.length() > 0 {
                return symbols
            }
        }
    }
    return nil
}

// Instruction.arrangement_strings extracts arrangement specifiers from XML explanations as strings
function (mutable instruction: &Instruction).arrangement_strings() -> ([string], ArngShape) {
    let mutable arrangements: [string] = nil
    let mnemonic = instruction.mnemonic()
    let mutable ashape = DEFAULT_ARNGS
    when mnemonic is {
        "UMOV" => {
            return (instruction.extract_umov_arrangements(), DEFAULT_ARNGS)
        }
        "INS" => {
            arrangements = arrangements.appending_all(["16B", "8H", "4S", "2D"])
            return (arrangements, DEFAULT_ARNGS)
        }
    }
    ashape = instruction.arng_shape()
    let mutable target_symbol: string = ""
    if ashape == LONG_ARNGS or ashape == NARROW_ARNGS {
        let symbols = instruction.arrangement_symbols()
        if symbols.length() >= 2 {
            target_symbol = "<" + symbols[symbols.length() - 1] + ">"
        }
    } else if ashape == WIDE_ARNGS {
        let symbols = instruction.arrangement_symbols()
        if symbols.length() >= 2 {
            target_symbol = "<" + symbols[0] + ">"
        }
    }
    let mutable non_target = ({string: boolean})::new()
    for (_, explanation) in instruction.explanations.explanations {
        let definition = explanation.definition
        if definition.table.t_group.t_body.row != nil {
            let is_target = target_symbol == "" or target_symbol == strings::trim_space(explanation.symbol.value)
            for (_, row) in definition.table.t_group.t_body.row {
                for (_, entry) in row.entries {
                    if entry.class == "symbol" {
                        let v = strings::trim_space(entry.value)
                        if is_target {
                            arrangements = arrangements.appending(v)
                        } else {
                            {
                                let (eb, _, _) = parse_arrangement(v)
                                if eb > 0 {
                                    non_target[v] = false
                                }
                            }
                        }
                    }
                }
            }
        }
    }
    verify_non_target_arrangements(instruction.mnemonic(), ashape, arrangements, non_target)
    let fixed_arrangements = instruction.extract_fixed_arrangements()
    arrangements = arrangements.extend(fixed_arrangements)
    arrangements = remove_duplicates(arrangements)
    return (arrangements, ashape)
}

// verify_non_target_arrangements checks that non-target symbol arrangements are the
// expected transformed versions of the target arrangements (half/double elemBits).
function verify_non_target_arrangements(mnemonic: string, ashape: ArngShape, target: [string], mutable non_target: {string: boolean}) {
    if ashape == DEFAULT_ARNGS or non_target.length() == 0 {
        return
    }
    when mnemonic is {
        "FCVTN" | "FCVTXN" => {
            return
        }
    }
    for t in target {
        let (eb, _, _) = parse_arrangement(t)
        if eb == 0 {
            continue
        }
        let mutable expected_elem_bits: integer = 0
        when ashape is {
            LONG_ARNGS => {
                expected_elem_bits = eb * 2
            }
            NARROW_ARNGS | WIDE_ARNGS => {
                expected_elem_bits = eb / 2
            }
        }
        if expected_elem_bits == 0 {
            continue
        }
        for nt in non_target.keys() {
            let (nt_eb, _, _) = parse_arrangement(nt)
            if nt_eb == expected_elem_bits {
                non_target[nt] = true
            }
        }
    }
    let mutable unexplained: [string] = nil
    for (nt, explained) in non_target {
        if not explained {
            unexplained = unexplained.appending(nt)
        }
    }
    if unexplained.length() > 0 {
        sort::strings(unexplained)
        panic(fmt::sprintf("%s: non-target arrangements not explained by target: %v\ntarget: %v", mnemonic, unexplained, target))
    }
}

// Instruction.reg_diagram_arng_shape returns the expected arrangement shape based on RegDiagram for NEON.
// Used for cross-check verification by ArngShape() only.
function (mutable instruction: &Instruction).reg_diagram_arng_shape() -> ArngShape {
    for (_, class_val) in instruction.classes.iclass {
        let ps_name = class_val.reg_diagram.ps_name
        if strings::contains(ps_name, "_L.") or strings::has_suffix(ps_name, "_L") or strings::has_suffix(ps_name, "_P") {
            return LONG_ARNGS
        }
        if strings::contains(ps_name, "_W.") or strings::has_suffix(ps_name, "_W") {
            return WIDE_ARNGS
        }
        if strings::contains(ps_name, "_N.") or strings::has_suffix(ps_name, "_N") {
            return NARROW_ARNGS
        }
    }
    when instruction.mnemonic() is {
        "FCVTN" => {
            return NARROW_ARNGS
        }
        "SHLL" => {
            return LONG_ARNGS
        }
    }
    return DEFAULT_ARNGS
}

// Instruction.arng_shape returns the arrangement shape.
// Returns UnsupportedArngs for instructions we don't support yet - those will not be emitted.
// If we were not able to classify the instruction, panic to prevent wrong yaml generation.
export function (mutable instruction: &Instruction).arng_shape() -> ArngShape {
    let symbols = instruction.arrangement_symbols()
    if symbols == nil {
        return UNSUPPORTED_ARNGS
    }
    for s in symbols {
        when s is {
            "T" | "Ta" | "Tb" => {
            }
            "Ts" => {
                return UNSUPPORTED_ARNGS
            }
            _ => {
                if not fixed_arrangement_re.match_string("." + s) {
                    panic(fmt::sprintf("ArngShape: unknown arrangement symbol %q in %q (symbols: %v)", s, instruction.mnemonic(), symbols))
                }
            }
        }
    }
    let mutable shape: ArngShape = 0
    if symbols.length() == 1 {
        if symbols[0] == "Ta" or symbols[0] == "Tb" {
            panic(fmt::sprintf("ArngShape: unexpected lone %q in %q (symbols: %v)", symbols[0], instruction.mnemonic(), symbols))
        }
        shape = DEFAULT_ARNGS
    } else {
        {
            let mnemonic = instruction.mnemonic()
            when mnemonic is {
                "XTN" | "SQXTN" | "UQXTN" | "SQXTUN" | "ADDHN" | "SUBHN" | "RADDHN" | "RSUBHN" | "SHRN" | "RSHRN" | "SQSHRN" | "SQRSHRN" | "SQSHRUN" | "SQRSHRUN" | "UQSHRN" | "UQRSHRN" | "FCVTN" | "FCVTXN" => {
                    shape = NARROW_ARNGS
                }
                "SXTL" | "UXTL" | "SADDLP" | "UADDLP" | "SADALP" | "UADALP" | "SMULL" | "UMULL" | "PMULL" | "SADDL" | "UADDL" | "SSUBL" | "USUBL" | "SSHLL" | "USHLL" | "SHLL" | "SABAL" | "UABAL" | "SABDL" | "UABDL" | "SMLAL" | "UMLAL" | "SMLSL" | "UMLSL" | "SQDMLAL" | "SQDMLSL" | "SQDMULL" | "FCVTL" => {
                    shape = LONG_ARNGS
                }
                "SADDW" | "UADDW" | "SSUBW" | "USUBW" => {
                    shape = WIDE_ARNGS
                }
                "USDOT" | "SDOT" | "UDOT" | "SUDOT" | "BFDOT" | "FDOT" | "MLA" | "MLS" | "MUL" | "PMUL" | "FCMLA" | "FCADD" | "BFCVTN" | "BFMLAL" | "BFMMLA" | "FMMLA" | "SMMLA" | "UMMLA" | "USMMLA" => {
                    return UNSUPPORTED_ARNGS
                }
                "TBL" | "TBX" => {
                    shape = DEFAULT_ARNGS
                }
                _ => {
                    panic(fmt::sprintf("ArngShape: unhandled non-uniform arrangement instruction %q (symbols: %v)", mnemonic, symbols))
                }
            }
        }
    }
    if shape != instruction.reg_diagram_arng_shape() {
        panic(fmt::sprintf("ArngShape: cross-check failed for %q (symbols: %v): %v but regDiagram says %v", instruction.mnemonic(), symbols, shape, instruction.reg_diagram_arng_shape()))
    }
    return shape
}

// remove_duplicates removes duplicate strings from a slice
function remove_duplicates(slice: [string]) -> [string] {
    let mutable keys = ({string: boolean})::new()
    let mutable result = ([string])::with_length(0)
    for item in slice {
        {
            let (_, value) = keys[item]
            if not value {
                keys[item] = true
                result = result.appending(item)
            }
        }
    }
    return result
}

// parse_arrangement gets element bits and lanes number from arrangement string like "4S", "2D", "16B"
function parse_arrangement(arrangement: string) -> (integer, integer, integer) {
    let mutable elem_bits: integer = 0
    let mutable lanes: integer = 0
    if arrangement.length() < 2 {
        return (0, 0, 0)
    }
    let lanes_str = arrangement[..<arrangement.length() - 1]
    let elem_type = arrangement[arrangement.length() - 1..]
    let (_re_0_0, err) = strconv::atoi(lanes_str)
    lanes = _re_0_0
    if err != nil {
        return (0, 0, 0)
    }
    when elem_type is {
        "B" => {
            elem_bits = 8
        }
        "H" => {
            elem_bits = 16
        }
        "S" => {
            elem_bits = 32
        }
        "D" => {
            elem_bits = 64
        }
        _ => {
            return (0, 0, 0)
        }
    }
    return (elem_bits, elem_bits * lanes, lanes)
}

// asm_template_to_string converts an xmlspec.AsmTemplate structure to a string
function asm_template_to_string(template: xmlspec::AsmTemplate) -> string {
    let mutable result = strings::Builder {}
    for (_, content) in template.text_a {
        result.write_string(content.value)
    }
    return result.string()
}

// Instruction.templates returns operand templates
function (mutable instruction: &Instruction).templates() -> [Template] {
    let mutable operands: [Operand] = nil
    let mutable asm_template = ""
    label 'search_template:
    for (_, class_val) in instruction.classes.iclass {
        for (_, encoding) in class_val.encodings {
            let cur_asm_template = asm_template_to_string(encoding.asm_template)
            if strings::contains(cur_asm_template, ">.") and cur_asm_template != asm_template {
                asm_template = cur_asm_template
                break 'search_template
            }
        }
    }
    operands = instruction.operands(asm_template)
    return [Template { operands: operands, instruction: instruction }]
}

// Instruction.documentation extracts detailed instruction documentation from the XML
export function (instruction: &Instruction).documentation() -> string {
    let mutable documentation = instruction.title
    if instruction.desc.authored.paragraphs.length() > 0 {
        documentation = instruction.desc.authored.paragraphs[0].text
    }
    return documentation
}

// Instruction.brief returns the brief description from XML
export function (instruction: &Instruction).brief() -> string {
    if instruction.desc.brief.para.length() > 0 {
        return strings::trim_space(instruction.desc.brief.para[0].text)
    }
    return ""
}
