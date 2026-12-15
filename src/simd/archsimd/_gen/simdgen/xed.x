// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/simd/archsimd/_gen/simdgen/xed.x
module main

import fmt
import log
import maps
import reflect
import regexp
import slices
import strconv
import strings
import simd.archsimd._gen.unify
import "golang.org/x/arch/x86/xeddata"

export const NOT_REG_CLASS = 0

export const VREG_CLASS = 1

export const GREG_CLASS = 2

// InstVariant is a bitmap indicating a variant of an instruction that has
// optional parameters.
type InstVariant = uint8

const INST_VARIANT_NONE: InstVariant = 0

// INST_VARIANT_MASKED indicates that this is the masked variant of an
// optionally-masked instruction.
const INST_VARIANT_MASKED: InstVariant = 2

let mutable operand_remarks: integer

let skip_mem_ops_instrs: {string: boolean} = {
    "SHA1MSG1": true,
    "SHA1MSG2": true,
    "SHA1RNDS4": true,
    "SHA1NEXTE": true,
    "SHA256MSG1": true,
    "SHA256MSG2": true,
    "SHA256RNDS2": true,
    "VPBLENDVB": true,
}

// TODO: Doc. Returns Values with Def domains.
function load_xed(xed_path: string) -> [&unify::Value] {
    let (db, mutable err) = xeddata::new_database(xed_path)
    if err != nil {
        log::fatalf("open database: %v", err)
    }
    let mutable defs: [&unify::Value] = nil
    struct OpData {
        inst: &xeddata::Inst,
        ops: [Operand_inner],
        mem: string,
    }
    let mutable mem_ops = ({string: [OpData]})::with_capacity(0)
    let other_ops = ({string: [OpData]})::with_capacity(0)
    let append_defs = function(inst: &xeddata::Inst, ops: [Operand_inner], add_fields: {string: string}) {
        apply_quirks(inst, ops)
        let defs_pos = defs.length()
        defs = defs.extend(inst_to_u_val(inst, ops, add_fields))
        if *flag_debug_xed {
            {
                let mutable i = defs_pos
                while i < defs.length() {
                    let (y, _) = yaml.marshal(defs[i])
                    fmt::printf("==>\n%s\n", y)
                    i += 1
                }
            }
        }
    }
    err = xeddata::walk_insts(xed_path, function(mutable inst: &xeddata::Inst) {
        inst.pattern = xeddata::expand_states(db, inst.pattern)
        when {
            inst.real_opcode == "N" => {
                return
            }
            not (strings::has_prefix(inst.extension, "AVX") or strings::has_prefix(inst.extension, "SHA") or inst.extension == "FMA" or inst.extension == "VAES") => {
                return
            }
        }
        if *flag_debug_xed {
            fmt::printf("%s:\n%+v\n", inst.pos, inst)
        }
        let (ops, err) = decode_operands(db, strings::fields(inst.operands))
        if err != nil {
            operand_remarks += 1
            if *verbose {
                log::printf("%s: [%s] %s", inst.pos, inst.opcode(), err)
            }
            return
        }
        let mutable data: {string: [OpData]} = nil
        let opcode = inst.opcode()
        let mem = check_mem(ops)
        if mem == "hasMem" and not skip_mem_ops_instrs[opcode] {
            data = mem_ops
        } else {
            data = other_ops
        }
        {
            let (_, ok) = data[opcode]
            if not ok {
                let mutable s = ([OpData])::with_length(1)
                s[0] = OpData { inst: inst, ops: ops, mem: mem }
                data[opcode] = s
            } else {
                data[opcode] = data[opcode].appending(OpData { inst: inst, ops: ops, mem: mem })
            }
        }
    })
    for s in other_ops.values() {
        for o in s {
            let mutable add_fields = ({string: string})::new()
            if o.mem == "noMem" {
                let opcode = o.inst.opcode()
                {
                    let (ms, ok) = mem_ops[opcode]
                    if ok and not strings::has_prefix(opcode, "VMOV") {
                        let (feat1, ok1) = decode_cpu_feature(o.inst)
                        let mutable feat1_match: string = ""
                        let mutable feat2_match: string = ""
                        let mutable match_idx = -1
                        let mutable feat_mismatch_cnt: integer = 0
                        label 'outer:
                        for (i, m) in ms {
                            let mutable feat_mismatch: boolean = false
                            let (feat2, ok2) = decode_cpu_feature(m.inst)
                            if not ok1 or not ok2 {
                                continue
                            }
                            if feat1 != feat2 {
                                feat_mismatch = true
                                feat_mismatch_cnt += 1
                            }
                            if o.ops.length() == m.ops.length() {
                                for j in 0..<o.ops.length() {
                                    if reflect::type_of(o.ops[j]) == reflect::type_of(m.ops[j]) {
                                        let (v1, ok3) = try_as<OperandVReg>(o.ops[j])
                                        let (v2, _) = try_as<OperandVReg>(m.ops[j])
                                        if not ok3 {
                                            continue
                                        }
                                        if v1.vec_shape != v2.vec_shape {
                                            continue 'outer
                                        }
                                    } else {
                                        let (_, ok3) = try_as<OperandVReg>(o.ops[j])
                                        let (_, ok4) = try_as<OperandMem>(m.ops[j])
                                        if not ok3 or not ok4 or not o.ops[j].common().action.r {
                                            continue 'outer
                                        }
                                    }
                                }
                                match_idx = i
                                feat1_match = feat1
                                feat2_match = feat2
                                if feat_mismatch_cnt > 1 {
                                    panic(fmt::sprintf("multiple feature mismatch vbcst memops detected for %s, simdgen failed to distinguish", opcode))
                                }
                                if not feat_mismatch {
                                    break
                                }
                            }
                        }
                        if match_idx != -1 {
                            mem_ops[opcode] = mem_ops[opcode][..<match_idx].extend(mem_ops[opcode][match_idx + 1..])
                            add_fields["memFeatures"] = "vbcst"
                            if feat1_match != feat2_match {
                                add_fields["memFeaturesData"] = fmt::sprintf("feat1=%s;feat2=%s", feat1_match, feat2_match)
                            }
                        }
                    }
                }
            }
            append_defs(o.inst, o.ops, add_fields)
        }
    }
    for ms in mem_ops.values() {
        for m in ms {
            if *verbose {
                log::printf("mem op not merged: %s, %v\n", m.inst.opcode(), m)
            }
            append_defs(m.inst, m.ops, nil)
        }
    }
    if err != nil {
        log::fatalf("walk insts: %v", err)
    }
    if unknown_features.length() > 0 {
        if not (*verbose) {
            let mutable n_inst = 0
            for insts in unknown_features.values() {
                n_inst += insts.length()
            }
            log::printf("%d unhandled CPU features for %d instructions (use -v for details)", unknown_features.length(), n_inst)
        } else {
            let keys = slices::sorted(maps::keys(unknown_features))
            for key in keys {
                log::printf("unhandled ISASet %s", key)
                log::printf("  opcodes: %s", slices::sorted(maps::keys(unknown_features[key])))
            }
        }
    }
    return defs
}

let mutable mask_required_re = regexp::must_compile("VPCOMPRESS[BWDQ]|VCOMPRESSP[SD]|VPEXPAND[BWDQ]|VEXPANDP[SD]")

let mutable mask_optional_re = regexp::must_compile("VPCMP(EQ|GT|U)?[BWDQ]|VCMPP[SD]")

function apply_quirks(inst: &xeddata::Inst, mutable ops: [Operand_inner]) {
    let opc = inst.opcode()
    when {
        mask_required_re.match_string(opc) => {
            for (i, op) in ops {
                {
                    let (mutable op, ok) = try_as<OperandMask>(op)
                    if ok {
                        op.optional = false
                        ops[i] = op
                    }
                }
            }
        }
        mask_optional_re.match_string(opc) => {
            for (i, op) in ops {
                {
                    let (mutable op, ok) = try_as<OperandMask>(op)
                    if ok and op.operand_common.action.r {
                        op.optional = true
                        ops[i] = op
                    }
                }
            }
        }
    }
}

struct OperandCommon {
    action: OperandAction,
}

// OperandAction defines whether this operand is read and/or written.
// TODO: Should this live in [xeddata.Operand]?
struct OperandAction {
    r: boolean,
    w: boolean,
    cr: boolean,
    cw: boolean,
}

struct OperandMem {
    operand_common: OperandCommon,
    vec_shape: VecShape,
    elem_base_type: ScalarBaseType,
    vbcst: boolean,
    unknown: boolean,
}

function (self_recv: OperandMem).common() -> OperandCommon {
    return self_recv.operand_common.common()
}

struct VecShape {
    elem_bits: integer,
    bits: integer,
    fixed_name: string,
}

struct OperandVReg {
    operand_common: OperandCommon,
    vec_shape: VecShape,
    elem_base_type: ScalarBaseType,
}

function (self_recv: OperandVReg).common() -> OperandCommon {
    return self_recv.operand_common.common()
}

struct OperandGReg {
    operand_common: OperandCommon,
    vec_shape: VecShape,
    elem_base_type: ScalarBaseType,
}

function (self_recv: OperandGReg).common() -> OperandCommon {
    return self_recv.operand_common.common()
}

// OperandMask is a vector mask.
// Regardless of the actual mask representation, the `VecShape` of this operand
// corresponds to the "bit for bit" type of mask. That is, elemBits gives the
// element width covered by each mask element, and bits/elemBits gives the total
// number of mask elements. (bits gives the total number of bits as if this were
// a bit-for-bit mask, which may be meaningless on its own.)
struct OperandMask {
    operand_common: OperandCommon,
    vec_shape: VecShape,
    all_masks: boolean,
    optional: boolean,
}

function (self_recv: OperandMask).common() -> OperandCommon {
    return self_recv.operand_common.common()
}

struct OperandImm {
    operand_common: OperandCommon,
    bits: integer,
}

function (self_recv: OperandImm).common() -> OperandCommon {
    return self_recv.operand_common.common()
}

interface Operand_inner {
    private function common() -> OperandCommon
    private function add_to_def(b: &unify::DefBuilder)
}

function str_val(s: any) -> &unify::Value {
    return unify::new_value(unify::new_string_exact(fmt::sprint(s)))
}

function (o: OperandCommon).common() -> OperandCommon {
    return o
}

function (o: OperandMem).add_to_def(mutable b: &unify::DefBuilder) {
    b.add("class", str_val("memory"))
    if o.unknown {
        return
    }
    let (base_domain, err) = unify::new_string_regex(o.elem_base_type.regex())
    if err != nil {
        panic("parsing baseRe: " + err.error())
    }
    b.add("base", unify::new_value(base_domain))
    b.add("bits", str_val(o.vec_shape.bits))
    if o.vec_shape.elem_bits != o.vec_shape.bits {
        b.add("elemBits", str_val(o.vec_shape.elem_bits))
    }
}

function (o: OperandVReg).add_to_def(mutable b: &unify::DefBuilder) {
    let (base_domain, err) = unify::new_string_regex(o.elem_base_type.regex())
    if err != nil {
        panic("parsing baseRe: " + err.error())
    }
    b.add("class", str_val("vreg"))
    b.add("bits", str_val(o.vec_shape.bits))
    b.add("base", unify::new_value(base_domain))
    if o.vec_shape.elem_bits != o.vec_shape.bits {
        b.add("elemBits", str_val(o.vec_shape.elem_bits))
    }
    if o.vec_shape.fixed_name != "" {
        b.add("fixedReg", str_val(o.vec_shape.fixed_name))
    }
}

function (o: OperandGReg).add_to_def(mutable b: &unify::DefBuilder) {
    let (base_domain, err) = unify::new_string_regex(o.elem_base_type.regex())
    if err != nil {
        panic("parsing baseRe: " + err.error())
    }
    b.add("class", str_val("greg"))
    b.add("bits", str_val(o.vec_shape.bits))
    b.add("base", unify::new_value(base_domain))
    if o.vec_shape.elem_bits != o.vec_shape.bits {
        b.add("elemBits", str_val(o.vec_shape.elem_bits))
    }
    if o.vec_shape.fixed_name != "" {
        b.add("fixedReg", str_val(o.vec_shape.fixed_name))
    }
}

function (o: OperandMask).add_to_def(mutable b: &unify::DefBuilder) {
    b.add("class", str_val("mask"))
    if o.all_masks {
        return
    }
    b.add("elemBits", str_val(o.vec_shape.elem_bits))
    b.add("bits", str_val(o.vec_shape.bits))
    if o.vec_shape.fixed_name != "" {
        b.add("fixedReg", str_val(o.vec_shape.fixed_name))
    }
}

function (o: OperandImm).add_to_def(mutable b: &unify::DefBuilder) {
    b.add("class", str_val("immediate"))
    b.add("bits", str_val(o.bits))
}

let action_encoding: {string: OperandAction} = {
    "r": OperandAction { r: true },
    "cr": OperandAction { r: true, cr: true },
    "w": OperandAction { w: true },
    "cw": OperandAction { w: true, cw: true },
    "rw": OperandAction { r: true, w: true },
    "crw": OperandAction { r: true, w: true, cr: true },
    "rcw": OperandAction { r: true, w: true, cw: true },
}

function decode_operand(db: &xeddata::Database, operand: string) -> (Operand_inner, Error) {
    let (op, err) = xeddata::new_operand(db, operand)
    if err != nil {
        log::fatalf("parsing operand %q: %v", operand, err)
    }
    if *flag_debug_xed {
        fmt::printf("  %+v\n", op)
    }
    if strings::has_prefix(op.name, "EMX_BROADCAST") {
        return (nil, nil)
    }
    let (action, ok) = action_encoding[op.action]
    if not ok {
        return (nil, fmt::errorf("unknown action %q", op.action))
    }
    let common = OperandCommon { action: action }
    let lhs = op.name_lhs()
    if strings::has_prefix(lhs, "MEM") {
        if op.width == "vv" and (op.attributes["TXT=BCASTSTR"] or op.attributes["TXT=VPBROADCASTD"]) {
            let (base_type, elem_bits, ok) = decode_type(op)
            if not ok {
                return (nil, fmt::errorf("failed to decode memory width %q", operand))
            }
            let shape = VecShape { elem_bits: elem_bits, bits: elem_bits }
            return (OperandMem { operand_common: common, vec_shape: shape, elem_base_type: base_type, vbcst: true, unknown: false }, nil)
        } else {
            let (base_type, elem_bits, ok) = decode_type(op)
            if not ok {
                return (nil, fmt::errorf("failed to decode memory width %q", operand))
            }
            let size_str = db.width_size(op.width, xeddata::op_size64)
            let (bytes, err) = strconv::atoi(size_str)
            if err != nil {
                return (nil, fmt::errorf("failed to decode memory width %q: %s", operand, err))
            }
            if bytes > 0 {
                let mem_bits = bytes * 8
                let shape = VecShape { elem_bits: elem_bits, bits: mem_bits }
                return (OperandMem { operand_common: common, vec_shape: shape, elem_base_type: base_type, vbcst: false, unknown: false }, nil)
            }
        }
        return (OperandMem { operand_common: common, unknown: true }, nil)
    } else if strings::has_prefix(lhs, "REG") {
        if op.width == "mskw" {
            return (OperandMask { operand_common: common, optional: op.attributes["TXT=ZEROSTR"] }, nil)
        } else {
            let (class_val, reg_bits, fixed_reg) = decode_reg(op)
            if class_val == NOT_REG_CLASS {
                return (nil, fmt::errorf("failed to decode register %q", operand))
            }
            let (base_type, elem_bits, ok) = decode_type(op)
            if not ok {
                return (nil, fmt::errorf("failed to decode register width %q", operand))
            }
            let mutable shape = VecShape { elem_bits: elem_bits, bits: reg_bits, fixed_name: fixed_reg }
            if class_val == VREG_CLASS {
                return (OperandVReg { operand_common: common, vec_shape: shape, elem_base_type: base_type }, nil)
            }
            let m = min(shape.bits, shape.elem_bits)
            (shape.bits, shape.elem_bits) = (m, m)
            return (OperandGReg { operand_common: common, vec_shape: shape, elem_base_type: base_type }, nil)
        }
    } else if strings::has_prefix(lhs, "IMM") {
        let (_, bits, ok) = decode_type(op)
        if not ok {
            return (nil, fmt::errorf("failed to decode register width %q", operand))
        }
        return (OperandImm { operand_common: common, bits: bits }, nil)
    }
    return (nil, fmt::errorf("unknown operand LHS %q in %q", lhs, operand))
}

function decode_operands(db: &xeddata::Database, operands: [string]) -> ([Operand_inner], Error) {
    let mutable ops: [Operand_inner] = nil
    for o in operands {
        let (op, err) = decode_operand(db, o)
        if err != nil {
            return (nil, err)
        }
        if op != nil {
            ops = ops.appending(op)
        }
    }
    {
        let err = infer_mask_sizes(ops)
        if err != nil {
            return (nil, fmt::errorf("%w in operands %+v", err, operands))
        }
    }
    return (ops, nil)
}

function infer_mask_sizes(mutable ops: [Operand_inner]) -> Error {
    let infer_mask = function(r: boolean, w: boolean) -> Error {
        let mutable masks: [integer] = nil
        let mutable r_sizes: [VecShape] = nil
        let mutable w_sizes: [VecShape] = nil
        let mutable sizes: [VecShape] = nil
        let mutable all_masks = true
        let mutable has_w_mask = false
        for (i, op) in ops {
            let action = op.common().action
            {
                let (_, ok) = try_as<OperandMask>(op)
                if ok {
                    if action.r and action.w {
                        return fmt::errorf("unexpected rw mask")
                    }
                    if action.r == r or action.w == w {
                        masks = masks.appending(i)
                    }
                    if action.w {
                        has_w_mask = true
                    }
                } else {
                    all_masks = false
                    {
                        let (reg, ok) = try_as<OperandVReg>(op)
                        if ok {
                            if action.r {
                                r_sizes = r_sizes.appending(reg.vec_shape)
                            }
                            if action.w {
                                w_sizes = w_sizes.appending(reg.vec_shape)
                            }
                        }
                    }
                }
            }
        }
        if masks.length() == 0 {
            return nil
        }
        if r {
            sizes = r_sizes
            if sizes.length() == 0 {
                sizes = w_sizes
            }
        }
        if w {
            sizes = w_sizes
            if sizes.length() == 0 {
                sizes = r_sizes
            }
        }
        if sizes.length() == 0 {
            if all_masks {
                for i in masks {
                    let mutable m = assert_as<OperandMask>(ops[i])
                    m.all_masks = true
                    ops[i] = m
                }
                return nil
            }
            return fmt::errorf("cannot infer mask size: no register operands")
        }
        let (mutable shape, ok) = singular(sizes)
        if not ok {
            if not has_w_mask and w_sizes.length() == 1 and masks.length() == 1 {
                shape = w_sizes[0]
            } else {
                return fmt::errorf("cannot infer mask size: multiple register sizes %v", sizes)
            }
        }
        for i in masks {
            let mutable m = assert_as<OperandMask>(ops[i])
            m.vec_shape = shape
            ops[i] = m
        }
        return nil
    }
    {
        let err = infer_mask(true, false)
        if err != nil {
            return err
        }
    }
    {
        let err = infer_mask(false, true)
        if err != nil {
            return err
        }
    }
    return nil
}

// add_operands_to_def adds "in", "inVariant", and "out" to an instruction Def.
// Optional mask input operands are added to the inVariant field if
// variant&instVariantMasked, and omitted otherwise.
function add_operands_to_def(ops: [Operand_inner], mutable inst_db: &unify::DefBuilder, variant: InstVariant) {
    let mutable in_vals: [&unify::Value] = nil
    let mutable in_var: [&unify::Value] = nil
    let mutable out_vals: [&unify::Value] = nil
    let mutable asm_pos = 0
    for op in ops {
        let mutable db = unify::DefBuilder {}
        op.add_to_def(&db)
        db.add("asmPos", unify::new_value(unify::new_string_exact(fmt::sprint(asm_pos))))
        let action = op.common().action
        let mutable asm_count = 1
        if action.r {
            let in_val = unify::new_value(db.build())
            {
                let (mask, ok) = try_as<OperandMask>(op)
                if ok and mask.optional {
                    if variant & INST_VARIANT_MASKED != 0 {
                        in_var = in_var.appending(in_val)
                    } else {
                        asm_count = 0
                    }
                } else {
                    in_vals = in_vals.appending(in_val)
                }
            }
        }
        if action.w {
            let out_val = unify::new_value(db.build())
            out_vals = out_vals.appending(out_val)
        }
        asm_pos += asm_count
    }
    inst_db.add("in", unify::new_value(unify::new_tuple(in_vals...)))
    inst_db.add("inVariant", unify::new_value(unify::new_tuple(in_var...)))
    inst_db.add("out", unify::new_value(unify::new_tuple(out_vals...)))
    let mem_features = check_mem(ops)
    if mem_features != "noMem" {
        inst_db.add("memFeatures", unify::new_value(unify::new_string_exact(mem_features)))
    }
}

// check_mem checks the shapes of memory operand in the operation and returns the shape.
// Keep this function in sync with `decode_operand`.
function check_mem(ops: [Operand_inner]) -> string {
    let mutable mem_state = "noMem"
    let mutable mem: &OperandMem = nil
    let mutable mem_cnt = 0
    for op in ops {
        {
            let (mutable m, ok) = try_as<OperandMem>(op)
            if ok {
                mem = &m
                mem_cnt += 1
            }
        }
    }
    if mem != nil {
        if mem.unknown {
            mem_state = "unknown"
        } else if mem_cnt > 1 {
            mem_state = "tooManyMem"
        } else {
            mem_state = "hasMem"
        }
    }
    return mem_state
}

function inst_to_u_val(inst: &xeddata::Inst, ops: [Operand_inner], add_fields: {string: string}) -> [&unify::Value] {
    let (feature, ok) = decode_cpu_feature(inst)
    if not ok {
        return nil
    }
    let mutable vals: [&unify::Value] = nil
    vals = vals.appending(inst_to_u_val1(inst, ops, feature, INST_VARIANT_NONE, add_fields))
    if has_optional_mask(ops) {
        vals = vals.appending(inst_to_u_val1(inst, ops, feature, INST_VARIANT_MASKED, add_fields))
    }
    return vals
}

function inst_to_u_val1(inst: &xeddata::Inst, ops: [Operand_inner], feature: string, variant: InstVariant, add_fields: {string: string}) -> &unify::Value {
    let mutable db = unify::DefBuilder {}
    db.add("goarch", unify::new_value(unify::new_string_exact("amd64")))
    db.add("asm", unify::new_value(unify::new_string_exact(inst.opcode())))
    add_operands_to_def(ops, &db, variant)
    db.add("cpuFeature", unify::new_value(unify::new_string_exact(feature)))
    for (k, v) in add_fields {
        db.add(k, unify::new_value(unify::new_string_exact(v)))
    }
    if strings::contains(inst.pattern, "ZEROING=0") {
        db.add("zeroing", unify::new_value(unify::new_string_exact("false")))
    }
    let pos = unify::Pos { path: inst.pos.path, line: inst.pos.line }
    return unify::new_value_pos(db.build(), pos)
}

// decode_cpu_feature returns the CPU feature name required by inst. These match
// the names of the "Has*" feature checks in the simd package.
function decode_cpu_feature(inst: &xeddata::Inst) -> (string, boolean) {
    let mutable isa_set = inst.isa_set
    if isa_set == "" {
        isa_set = inst.extension
    }
    if strings::has_prefix(isa_set, "AVX512") {
        isa_set = isa_set_vl.replace_all_literal_string(isa_set, "")
    }
    let (feat, ok) = cpu_feature_map[isa_set]
    if not ok {
        let mutable imap = unknown_features[isa_set]
        if imap == nil {
            imap = ({string: struct {}})::new()
            unknown_features[isa_set] = imap
        }
        imap[inst.opcode()] = struct {}
        return ("", false)
    }
    if feat == "ignore" {
        return ("", false)
    }
    return (feat, true)
}

let mutable isa_set_vl = regexp::must_compile("_(128N?|256N?|512)$")

// cpu_feature_map maps from XED's "ISA_SET" (or "EXTENSION") to a CPU feature
// name to expose in the SIMD feature check API.
// See XED's datafiles/*/cpuid.xed.txt for how ISA set names map to CPUID flags.
let cpu_feature_map: {string: string} = {
    "AVX": "AVX",
    "AVX_VNNI": "AVXVNNI",
    "AVX2": "AVX2",
    "AVXAES": "AVXAES",
    "SHA": "SHA",
    "FMA": "FMA",
    "VAES": "VAES",
    "AVX512F": "AVX512",
    "AVX512BW": "AVX512",
    "AVX512CD": "AVX512",
    "AVX512DQ": "AVX512",
    "AVX512_BITALG": "AVX512BITALG",
    "AVX512_GFNI": "AVX512GFNI",
    "AVX512_VBMI": "AVX512VBMI",
    "AVX512_VBMI2": "AVX512VBMI2",
    "AVX512_VNNI": "AVX512VNNI",
    "AVX512_VPOPCNTDQ": "AVX512VPOPCNTDQ",
    "AVX512_VAES": "AVX512VAES",
    "AVX512_VPCLMULQDQ": "AVX512VPCLMULQDQ",
    "AVX10_2_RC": "ignore",
}

function init() {
    let features: {string: FeatureInfo} = {
        "AVX2": FeatureInfo { implies: ["AVX"] },
        "AVX512": FeatureInfo { implies: ["AVX2"] },
        "AVXAES": FeatureInfo { virtual: true, implies: ["AVX", "AES"] },
        "FMA": FeatureInfo { implies: ["AVX"] },
        "VAES": FeatureInfo { implies: ["AVX"] },
        "AVX512BITALG": FeatureInfo { implies: ["AVX512"] },
        "AVX512GFNI": FeatureInfo { implies: ["AVX512"] },
        "AVX512VBMI": FeatureInfo { implies: ["AVX512"] },
        "AVX512VBMI2": FeatureInfo { implies: ["AVX512"] },
        "AVX512VNNI": FeatureInfo { implies: ["AVX512"] },
        "AVX512VPOPCNTDQ": FeatureInfo { implies: ["AVX512"] },
        "AVX512VAES": FeatureInfo { implies: ["AVX512"] },
        "AVXVNNI": FeatureInfo { implies: ["AVX2"] },
        "AVXIFMA": FeatureInfo { implies: ["AVX2"] },
    }
    register_feature_info("amd64", GoarchFeatures { feature_var: "X86", features: features })
}

let mutable unknown_features = ({string: {string: struct {}}})::new()

// has_optional_mask returns whether there is an optional mask operand in ops.
function has_optional_mask(ops: [Operand_inner]) -> boolean {
    for op in ops {
        {
            let (op, ok) = try_as<OperandMask>(op)
            if ok and op.optional {
                return true
            }
        }
    }
    return false
}

function singular<T: Comparable>(xs: [T]) -> (T, boolean) {
    if xs.length() == 0 {
        return (*(&T::zero()), false)
    }
    for x in xs[1..] {
        if x != xs[0] {
            return (*(&T::zero()), false)
        }
    }
    return (xs[0], true)
}

struct FixedReg {
    class: integer,
    name: string,
    width: integer,
}

let fixed_reg_map: {string: FixedReg} = { "XED_REG_XMM0": FixedReg { class: VREG_CLASS, name: "x0", width: 128 } }

// decode_reg returns class (NOT_REG_CLASS, VREG_CLASS, GREG_CLASS, VREG_CLASS_FIXED,
// GREG_CLASS_FIXED), width in bits and reg name(if fixed).
// If the operand cannot be decided as a register, then the clas is NOT_REG_CLASS.
function decode_reg(op: &xeddata::Operand) -> (integer, integer, string) {
    if not strings::has_prefix(op.name_lhs(), "REG") {
        return (NOT_REG_CLASS, 0, "")
    }
    let rhs = op.name_rhs()
    if not strings::has_suffix(rhs, "()") {
        {
            let (fixed_reg, ok) = fixed_reg_map[rhs]
            if ok {
                return (fixed_reg.class, fixed_reg.width, fixed_reg.name)
            }
        }
        return (NOT_REG_CLASS, 0, "")
    }
    when {
        strings::has_prefix(rhs, "XMM_") => {
            return (VREG_CLASS, 128, "")
        }
        strings::has_prefix(rhs, "YMM_") => {
            return (VREG_CLASS, 256, "")
        }
        strings::has_prefix(rhs, "ZMM_") => {
            return (VREG_CLASS, 512, "")
        }
        strings::has_prefix(rhs, "GPR64_") | strings::has_prefix(rhs, "VGPR64_") => {
            return (GREG_CLASS, 64, "")
        }
        strings::has_prefix(rhs, "GPR32_") | strings::has_prefix(rhs, "VGPR32_") => {
            return (GREG_CLASS, 32, "")
        }
    }
    return (NOT_REG_CLASS, 0, "")
}

let mutable xtype_re = regexp::must_compile("^([iuf])([0-9]+)$")

// ScalarBaseType describes the base type of a scalar element. This is a Go
// type, but without the bit width suffix (with the exception of
// scalarBaseIntOrUint).
type ScalarBaseType = integer

const SCALAR_BASE_INT: ScalarBaseType = 0

const SCALAR_BASE_UINT: ScalarBaseType = 1

const SCALAR_BASE_INT_OR_UINT: ScalarBaseType = 2

const SCALAR_BASE_FLOAT: ScalarBaseType = 3

const SCALAR_BASE_COMPLEX: ScalarBaseType = 4

const SCALAR_BASE_B_FLOAT: ScalarBaseType = 5

const SCALAR_BASE_H_FLOAT: ScalarBaseType = 6

function (s: ScalarBaseType).regex() -> string {
    when s is {
        SCALAR_BASE_INT => {
            return "int"
        }
        SCALAR_BASE_UINT => {
            return "uint"
        }
        SCALAR_BASE_INT_OR_UINT => {
            return "int|uint"
        }
        SCALAR_BASE_FLOAT => {
            return "float"
        }
        SCALAR_BASE_COMPLEX => {
            return "complex"
        }
        SCALAR_BASE_B_FLOAT => {
            return "BFloat"
        }
        SCALAR_BASE_H_FLOAT => {
            return "HFloat"
        }
    }
    panic(fmt::sprintf("unknown scalar base type %d", s))
}

function decode_type(op: &xeddata::Operand) -> (ScalarBaseType, integer, boolean) {
    let mutable bits: integer = 0
    when op.xtype is {
        "bf8" => {
            return (SCALAR_BASE_B_FLOAT, 8, true)
        }
        "hf8" => {
            return (SCALAR_BASE_H_FLOAT, 8, true)
        }
        "bf16" => {
            return (SCALAR_BASE_B_FLOAT, 16, true)
        }
        "2f16" => {
            return (SCALAR_BASE_COMPLEX, 32, true)
        }
        "2i8" | "2I8" => {
            return (SCALAR_BASE_INT, 8, true)
        }
        "2u16" | "2U16" => {
            return (SCALAR_BASE_UINT, 16, true)
        }
        "2i16" | "2I16" => {
            return (SCALAR_BASE_INT, 16, true)
        }
        "4u8" | "4U8" => {
            return (SCALAR_BASE_UINT, 8, true)
        }
        "4i8" | "4I8" => {
            return (SCALAR_BASE_INT, 8, true)
        }
    }
    let m = xtype_re.find_string_submatch(op.xtype)
    if m == nil {
        return (0, 0, false)
    }
    (bits, _) = strconv::atoi(m[2])
    when m[1] is {
        "i" | "u" => {
            return (SCALAR_BASE_INT_OR_UINT, bits, true)
        }
        "f" => {
            return (SCALAR_BASE_FLOAT, bits, true)
        }
        _ => {
            panic("unreachable")
        }
    }
}
