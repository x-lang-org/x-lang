// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// NOTE: This currently only supports the advsimd (NEON) instruction class.

// Translated from go1.27.5 src/simd/archsimd/_gen/simdgen/arm64/load.go
module arm64

import sort
import simd.archsimd._gen.unify
import "golang.org/x/arch/arm64/instgen/xmlspec"

// parse_instructions loads and parses ARM64 instruction definitions from XML files at given path.
export function parse_instructions(path: string) -> ([&Instruction], Error) {
    let xml_insts = xmlspec::parse_xml_files(path)
    let mutable instructions: [&Instruction] = nil
    for (_, xml_inst) in xml_insts {
        if xml_inst == nil {
            continue
        }
        let mutable inst = &Instruction { instruction: xml_inst.instruction }
        if inst.mnemonic() == "" {
            continue
        }
        if inst.instr_class() != "advsimd" {
            continue
        }
        instructions = instructions.appending(inst)
    }
    sort::slice(instructions, function(i: integer, j: integer) -> boolean {
        return instructions[i].mnemonic() < instructions[j].mnemonic()
    })
    return (instructions, nil)
}

// load loads ARM64 instruction definitions from XML files at given path and returns them as unify values.
export function load(path: string) -> ([&unify::Value], Error) {
    let (instructions, err) = parse_instructions(path)
    if err != nil {
        return (nil, err)
    }
    let mutable defs: [&unify::Value] = nil
    for instruction in instructions {
        defs = defs.extend(instruction.emit_all())
    }
    return (defs, nil)
}
