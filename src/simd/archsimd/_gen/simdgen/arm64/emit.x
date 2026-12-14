// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/simd/archsimd/_gen/simdgen/arm64/emit.go
module arm64

import fmt
import strings
import simd.archsimd._gen.unify

// as_comment formats text as a comment
function as_comment(mutable text: string, width: integer) -> string {
    text = strings::trim_space(text)
    text = strings::replace_all(text, "&amp;", "&")
    text = strings::replace_all(text, "\n", " ")
    let words = strings::fields(text)
    let mutable lines: [string] = nil
    let mutable line = ""
    for w in words {
        if line != "" {
            line = line + " "
        }
        line = line + w
        if line.length() >= width {
            lines = lines.appending("// " + line)
            line = ""
        }
    }
    if line.length() > 0 {
        lines = lines.appending("// " + line)
    }
    return strings::join(lines, "\n")
}

// Operand.emit generates the unify.Value representation of this operand
export function (op: &Operand).emit() -> &unify::Value {
    let mutable op_db = unify::DefBuilder {}
    op_db.add("class", unify::new_value(unify::new_string_exact(op.class)))
    if op.base_type != "" {
        op_db.add("base", unify::new_value(unify::new_string_exact(op.base_type)))
    }
    if op.bits > 0 {
        op_db.add("bits", unify::new_value(unify::new_string_exact(fmt::sprint(op.bits))))
    }
    if op.elem_bits > 0 {
        op_db.add("elemBits", unify::new_value(unify::new_string_exact(fmt::sprint(op.elem_bits))))
    }
    if op.lanes > 0 {
        op_db.add("lanes", unify::new_value(unify::new_string_exact(fmt::sprint(op.lanes))))
    }
    if op.type == OPERAND_IMM {
        op_db.add("bits", unify::new_value(unify::new_string_exact("8")))
        if op.imm_max == 0 {
            op_db.add("const", unify::new_value(unify::new_string_exact("0")))
        } else {
            op_db.add("immOffset", unify::new_value(unify::new_string_exact("0")))
        }
        if op.imm_max > 0 {
            op_db.add("immMax", unify::new_value(unify::new_string_exact(fmt::sprint(op.imm_max))))
        }
    }
    if op.role != "" {
        op_db.add("role", unify::new_value(unify::new_string_exact(op.role)))
    }
    if op.list_number >= 0 {
        op_db.add("listNumber", unify::new_value(unify::new_string_exact(fmt::sprint(op.list_number))))
    }
    op_db.add("asmPos", unify::new_value(unify::new_string_exact(fmt::sprint(op.asm_pos))))
    return unify::new_value(op_db.build())
}

// Template.emit generates a single instruction Definition for the given arrangement.
export function (mutable template: &Template).emit(mutable arrangement: string) -> &unify::Value {
    let mutable db = unify::DefBuilder {}
    let mutable mnemonic = template.instruction.mnemonic()
    when mnemonic is {
        "INS" | "UMOV" => {
            arrangement = arrangement[arrangement.length() - 1..]
            mnemonic = "VMOV"
        }
        "DUP" => {
            arrangement = arrangement[arrangement.length() - 1..]
            mnemonic = "V" + mnemonic
        }
        _ => {
            let is_aes_or_sha = strings::has_prefix(mnemonic, "AES") or (mnemonic.length() > 3 and mnemonic[..<3] == "SHA" and mnemonic[3] >= '0' and mnemonic[3] <= '9')
            if not is_aes_or_sha {
                mnemonic = "V" + mnemonic
            }
        }
    }
    db.add("asm", unify::new_value(unify::new_string_exact(mnemonic)))
    db.add("arrangement", unify::new_value(unify::new_string_exact(arrangement)))
    db.add("goarch", unify::new_value(unify::new_string_exact("arm64")))
    db.add("cpuFeature", unify::new_value(unify::new_string_exact("NEON")))
    db.add("inVariant", unify::new_value(unify::new_tuple()))
    {
        let doc = template.instruction.documentation()
        if doc != "" {
            db.add("details", unify::new_value(unify::new_string_exact(as_comment(doc, 80))))
        }
    }
    let mutable in_vals: [&unify::Value] = nil
    let mutable out_vals: [&unify::Value] = nil
    for op in template.operands {
        if op.role == "destination" {
            out_vals = out_vals.appending(op.emit())
        } else {
            in_vals = in_vals.appending(op.emit())
        }
    }
    db.add("in", unify::new_value(unify::new_tuple(in_vals...)))
    db.add("out", unify::new_value(unify::new_tuple(out_vals...)))
    return unify::new_value(db.build())
}

// Instruction.emit_all generates instruction definitions for all arrangements of this instruction.
// Returns nil for instructions with UnsupportedArngs.
export function (mutable instruction: &Instruction).emit_all() -> [&unify::Value] {
    let mutable defs: [&unify::Value] = nil
    let mnemonic = instruction.mnemonic()
    let templates = instruction.templates()
    let (arrangements, ashape) = instruction.arrangements()
    if ashape == UNSUPPORTED_ARNGS {
        return nil
    }
    for template in templates {
        for arr in arrangements {
            let mutable updated_template = template
            updated_template.operands = ([Operand])::with_length(template.operands.length())
            updated_template.operands.copy_from(template.operands)
            let mutable vreg_pos = 0
            for i in 0..<updated_template.operands.length() {
                updated_template.operands[i].instantiate(arr, ashape, vreg_pos, mnemonic)
                if updated_template.operands[i].type == OPERAND_V_REG {
                    vreg_pos += 1
                }
            }
            defs = defs.appending(updated_template.emit(arr.arrangement))
        }
    }
    return defs
}
