// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/abi/abiutils.go
module abi

import cmd.compile.internal.base
import cmd.compile.internal.ir
import cmd.compile.internal.types
import cmd.internal.obj
import cmd.internal.src
import fmt
import math
import sync

// ABIParamResultInfo stores the results of processing a given
// function type to compute stack layout and register assignments. For
// each input and output parameter we capture whether the param was
// register-assigned (and to which register(s)) or the stack offset
// for the param if is not going to be passed in registers according
// to the rules in the Go internal ABI specification (1.17).
export struct ABIParamResultInfo {
    inparams: [ABIParamAssignment],
    outparams: [ABIParamAssignment],
    offset_to_spill_area: int64,
    spill_area_size_field: int64,
    in_registers_used_field: integer,
    out_registers_used_field: integer,
    config_field: &ABIConfig,
}

export function (a: &ABIParamResultInfo).config() -> &ABIConfig {
    return a.config_field
}

export function (a: &ABIParamResultInfo).in_params() -> [ABIParamAssignment] {
    return a.inparams
}

export function (a: &ABIParamResultInfo).out_params() -> [ABIParamAssignment] {
    return a.outparams
}

export function (a: &ABIParamResultInfo).in_registers_used() -> integer {
    return a.in_registers_used_field
}

export function (a: &ABIParamResultInfo).out_registers_used() -> integer {
    return a.out_registers_used_field
}

export function (mutable a: &ABIParamResultInfo).in_param(i: integer) -> &ABIParamAssignment {
    return &a.inparams[i]
}

export function (mutable a: &ABIParamResultInfo).out_param(i: integer) -> &ABIParamAssignment {
    return &a.outparams[i]
}

export function (a: &ABIParamResultInfo).spill_area_offset() -> int64 {
    return a.offset_to_spill_area
}

export function (a: &ABIParamResultInfo).spill_area_size() -> int64 {
    return a.spill_area_size_field
}

// ABIParamResultInfo.arg_width returns the amount of stack needed for all the inputs
// and outputs of a function or method, including ABI-defined parameter
// slots and ABI-defined spill slots for register-resident parameters.
// The name is inherited from (*Type).ArgWidth(), which it replaces.
export function (mutable a: &ABIParamResultInfo).arg_width() -> int64 {
    return a.spill_area_size_field + a.offset_to_spill_area - a.config_field.locals_offset()
}

// RegIndex stores the index into the set of machine registers used by
// the ABI on a specific architecture for parameter passing.  RegIndex
// values 0 through N-1 (where N is the number of integer registers
// used for param passing according to the ABI rules) describe integer
// registers; values N through M (where M is the number of floating
// point registers used).  Thus if the ABI says there are 5 integer
// registers and 7 floating point registers, then RegIndex value of 4
// indicates the 5th integer register, and a RegIndex value of 11
// indicates the 7th floating point register.
export type RegIndex = uint8

// ABIParamAssignment holds information about how a specific param or
// result will be passed: in registers (in which case 'Registers' is
// populated) or on the stack (in which case 'Offset' is set to a
// non-negative stack offset). The values in 'Registers' are indices
// (as described above), not architected registers.
export struct ABIParamAssignment {
    export type: &types::Type,
    export name: &ir::Name,
    export registers: [RegIndex],
    offset_field: int32,
}

// ABIParamAssignment.offset returns the stack offset for addressing the parameter that "a" describes.
// This will panic if "a" describes a register-allocated parameter.
export function (a: &ABIParamAssignment).offset() -> int32 {
    if a.registers.length() > 0 {
        base::fatalf("register allocated parameters have no offset")
    }
    return a.offset_field
}

// register_types returns a slice of the types of the registers
// corresponding to a slice of parameters.  The returned slice
// has capacity for one more, likely a memory type.
export function register_types(apa: [ABIParamAssignment]) -> [&types::Type] {
    let mutable rcount = 0
    for pa in apa {
        rcount += pa.registers.length()
    }
    if rcount == 0 {
        return ([&types::Type])::with_capacity(1)
    }
    let mutable rts = ([&types::Type])::with_capacity(rcount + 1)
    for pa in apa {
        if pa.registers.length() == 0 {
            continue
        }
        rts = append_param_types(rts, pa.type)
    }
    return rts
}

export function (pa: &ABIParamAssignment).register_types_and_offsets() -> ([&types::Type], [int64]) {
    let l = pa.registers.length()
    if l == 0 {
        return (nil, nil)
    }
    let typs = ([&types::Type])::with_capacity(l)
    let mutable offs = ([int64])::with_capacity(l)
    (offs, _) = append_param_offsets(offs, 0, pa.type)
    return (append_param_types(typs, pa.type), offs)
}

function append_param_types(mutable rts: [&types::Type], mutable t: &types::Type) -> [&types::Type] {
    let w = t.size()
    if w == 0 {
        return rts
    }
    if t.is_scalar() or t.is_ptr_shaped() or t.is_simd() {
        if t.is_complex() {
            let c = types::float_for_complex(t)
            return rts.appending_all([c, c])
        } else {
            if t.size() as integer <= types::reg_size or t.is_simd() {
                return rts.appending(t)
            }
            if t.is_signed() {
                rts = rts.appending(types::types[types::TINT32])
            } else {
                rts = rts.appending(types::types[types::TUINT32])
            }
            return rts.appending(types::types[types::TUINT32])
        }
    } else {
        let typ = t.kind()
        when typ is {
            types::TARRAY => {
                {
                    let mutable i = 0 as int64
                    while i < t.num_elem() {
                        rts = append_param_types(rts, t.elem())
                        i += 1
                    }
                }
            }
            types::TSTRUCT => {
                for f in t.fields() {
                    if f.type.size() > 0 {
                        rts = append_param_types(rts, f.type)
                    }
                }
            }
            types::TSLICE => {
                return append_param_types(rts, synth_slice)
            }
            types::TSTRING => {
                return append_param_types(rts, synth_string)
            }
            types::TINTER => {
                return append_param_types(rts, synth_iface)
            }
        }
    }
    return rts
}

// append_param_offsets appends the offset(s) of type t, starting from "at",
// to input offsets, and returns the longer slice and the next unused offset.
// at should already be aligned for t.
function append_param_offsets(mutable offsets: [int64], mutable at: int64, mutable t: &types::Type) -> ([int64], int64) {
    let w = t.size()
    if w == 0 {
        return (offsets, at)
    }
    if t.is_simd() {
        return (offsets.appending(at), at + w)
    }
    if t.is_scalar() or t.is_ptr_shaped() {
        if t.is_complex() or t.size() as integer > types::reg_size {
            let s = w / 2
            return (offsets.appending_all([at, at + s]), at + w)
        } else {
            return (offsets.appending(at), at + w)
        }
    } else {
        let typ = t.kind()
        when typ is {
            types::TARRAY => {
                let te = t.elem()
                {
                    let mutable i = 0 as int64
                    while i < t.num_elem() {
                        at = align(at, te)
                        (offsets, at) = append_param_offsets(offsets, at, te)
                        i += 1
                    }
                }
            }
            types::TSTRUCT => {
                let at0 = at
                for (i, f) in t.fields() {
                    at = at0 + f.offset
                    (offsets, at) = append_param_offsets(offsets, at, f.type)
                    if f.type.size() == 0 and i == t.num_fields() - 1 {
                        at += 1
                    }
                }
                at = align(at, t)
            }
            types::TSLICE => {
                return append_param_offsets(offsets, at, synth_slice)
            }
            types::TSTRING => {
                return append_param_offsets(offsets, at, synth_string)
            }
            types::TINTER => {
                return append_param_offsets(offsets, at, synth_iface)
            }
        }
    }
    return (offsets, at)
}

// ABIParamAssignment.frame_offset returns the frame-pointer-relative location that a function
// would spill its input or output parameter to, if such a spill slot exists.
// If there is none defined (e.g., register-allocated outputs) it panics.
// For register-allocated inputs that is their spill offset reserved for morestack;
// for stack-allocated inputs and outputs, that is their location on the stack.
// (In a future version of the ABI, register-resident inputs may lose their defined
// spill area to help reduce stack sizes.)
export function (a: &ABIParamAssignment).frame_offset(mutable i: &ABIParamResultInfo) -> int64 {
    if a.offset_field == -1 {
        base::fatalf("function parameter has no ABI-defined frame-pointer offset")
    }
    if a.registers.length() == 0 {
        return (a.offset_field as int64) - i.config_field.locals_offset()
    }
    return (a.offset_field as int64) + i.spill_area_offset() - i.config_field.locals_offset()
}

// RegAmounts holds a specified number of integer/float registers.
export struct RegAmounts {
    int_regs: integer,
    float_regs: integer,
}

// ABIConfig captures the number of registers made available
// by the ABI rules for parameter passing and result returning.
export struct ABIConfig {
    offset_for_locals: int64,
    reg_amounts: RegAmounts,
    which_field: obj::ABI,
}

// new_abi_config returns a new ABI configuration for an architecture with
// iRegsCount integer/pointer registers and fRegsCount floating point registers.
export function new_abi_config(i_regs_count: integer, f_regs_count: integer, offset_for_locals: int64, which: uint8) -> &ABIConfig {
    return &ABIConfig { offset_for_locals: offset_for_locals, reg_amounts: RegAmounts { int_regs: i_regs_count, float_regs: f_regs_count }, which_field: which as obj::ABI }
}

// ABIConfig.which returns the ABI number
export function (config: &ABIConfig).which() -> obj::ABI {
    return config.which_field
}

// ABIConfig.locals_offset returns the architecture-dependent offset from SP for args and results.
// In theory this is only used for debugging; it ought to already be incorporated into
// results from the ABI-related methods
export function (config: &ABIConfig).locals_offset() -> int64 {
    return config.offset_for_locals
}

// ABIConfig.float_index_for translates r into an index in the floating point parameter
// registers.  If the result is negative, the input index was actually for the
// integer parameter registers.
export function (config: &ABIConfig).float_index_for(r: RegIndex) -> int64 {
    return (r as int64) - (config.reg_amounts.int_regs as int64)
}

// ABIConfig.num_param_regs returns the total number of registers used to
// represent a parameter of the given type, which must be register
// assignable.
export function (config: &ABIConfig).num_param_regs(mutable typ: &types::Type) -> integer {
    let (int_regs, float_regs) = typ.registers()
    if int_regs == math::MAX_UINT8 and float_regs == math::MAX_UINT8 {
        base::fatalf("cannot represent parameters of type %v in registers", typ)
    }
    return (int_regs as integer) + (float_regs as integer)
}

// ABIConfig.abi_analyze_types takes slices of parameter and result types, and returns an ABIParamResultInfo,
// based on the given configuration.  This is the same result computed by config.ABIAnalyze applied to the
// corresponding method/function type, except that all the embedded parameter names are nil.
// This is intended for use by ssagen/ssa.go:(*state).rtcall, for runtime functions that lack a parsed function type.
export function (config: &ABIConfig).abi_analyze_types(params: [&types::Type], results: [&types::Type]) -> &ABIParamResultInfo {
    setup()
    let mutable s = AssignState { stack_offset: config.offset_for_locals, r_total: config.reg_amounts }
    let assign_params = function(params: [&types::Type], is_result: boolean) -> [ABIParamAssignment] {
        let mutable res = ([ABIParamAssignment])::with_length(params.length())
        for (i, param) in params {
            res[i] = s.assign_param(param, nil, is_result)
        }
        return res
    }
    let mutable info = &ABIParamResultInfo { config_field: config }
    info.inparams = assign_params(params, false)
    s.stack_offset = types::round_up(s.stack_offset, types::reg_size as int64)
    info.in_registers_used_field = s.r_used.int_regs + s.r_used.float_regs
    s.r_used = RegAmounts {}
    info.outparams = assign_params(results, true)
    info.offset_to_spill_area = align_to(s.stack_offset, types::reg_size)
    info.spill_area_size_field = align_to(s.spill_offset, types::reg_size)
    info.out_registers_used_field = s.r_used.int_regs + s.r_used.float_regs
    return info
}

// ABIConfig.abi_analyze_func_type takes a function type 'ft' and an ABI rules description
// 'config' and analyzes the function to determine how its parameters
// and results will be passed (in registers or on the stack), returning
// an ABIParamResultInfo object that holds the results of the analysis.
export function (config: &ABIConfig).abi_analyze_func_type(mutable ft: &types::Type) -> &ABIParamResultInfo {
    setup()
    let mutable s = AssignState { stack_offset: config.offset_for_locals, r_total: config.reg_amounts }
    let assign_params = function(params: [&types::Field], is_result: boolean) -> [ABIParamAssignment] {
        let mutable res = ([ABIParamAssignment])::with_length(params.length())
        for (i, param) in params {
            let mutable name: &ir::Name = nil
            if param.nname != nil {
                name = assert_as<&ir::Name>(param.nname)
            }
            res[i] = s.assign_param(param.type, name, is_result)
        }
        return res
    }
    let mutable info = &ABIParamResultInfo { config_field: config }
    info.inparams = assign_params(ft.recv_params(), false)
    s.stack_offset = types::round_up(s.stack_offset, types::reg_size as int64)
    info.in_registers_used_field = s.r_used.int_regs + s.r_used.float_regs
    s.r_used = RegAmounts {}
    info.outparams = assign_params(ft.results(), true)
    info.offset_to_spill_area = align_to(s.stack_offset, types::reg_size)
    info.spill_area_size_field = align_to(s.spill_offset, types::reg_size)
    info.out_registers_used_field = s.r_used.int_regs + s.r_used.float_regs
    return info
}

// ABIConfig.abi_analyze returns the same result as ABIAnalyzeFuncType, but also
// updates the offsets of all the receiver, input, and output fields.
// If setNname is true, it also sets the FrameOffset of the Nname for
// the field(s); this is for use when compiling a function and figuring out
// spill locations.  Doing this for callers can cause races for register
// outputs because their frame location transitions from BOGUS_FUNARG_OFFSET
// to zero to an as-if-AUTO offset that has no use for callers.
export function (mutable config: &ABIConfig).abi_analyze(mutable t: &types::Type, set_nname: boolean) -> &ABIParamResultInfo {
    let result = config.abi_analyze_func_type(t)
    for (i, f) in t.recv_params() {
        config.update_offset(result, f, result.inparams[i], false, set_nname)
    }
    for (i, f) in t.results() {
        config.update_offset(result, f, result.outparams[i], true, set_nname)
    }
    return result
}

function (config: &ABIConfig).update_offset(result: &ABIParamResultInfo, f: &types::Field, mutable a: ABIParamAssignment, is_result: boolean, set_nname: boolean) {
    if f.offset != types::BADWIDTH {
        base::fatalf("field offset for %s at %s has been set to %d", f.sym, base::fmt_pos(f.pos), f.offset)
    }
    if not is_result or a.registers.length() == 0 {
        let off = a.frame_offset(result)
        if set_nname and f.nname != nil {
            (assert_as<&ir::Name>(f.nname)).set_frame_offset(off)
            (assert_as<&ir::Name>(f.nname)).set_is_output_param_in_registers(false)
        }
    } else {
        if set_nname and f.nname != nil {
            let mutable fname = assert_as<&ir::Name>(f.nname)
            fname.set_is_output_param_in_registers(true)
            fname.set_frame_offset(0)
        }
    }
}

// RegAmounts.reg_string produces a human-readable version of a RegIndex.
function (c: &RegAmounts).reg_string(r: RegIndex) -> string {
    if r as integer < c.int_regs {
        return fmt::sprintf("I%d", r as integer)
    } else if r as integer < c.int_regs + c.float_regs {
        return fmt::sprintf("F%d", (r as integer) - c.int_regs)
    }
    return fmt::sprintf("<?>%d", r)
}

// ABIParamAssignment.to_string method renders an ABIParamAssignment in human-readable
// form, suitable for debugging or unit testing.
export function (ri: &ABIParamAssignment).to_string(mutable config: &ABIConfig, extra: boolean) -> string {
    let mutable regs = "R{"
    let mutable offname = "spilloffset"
    if ri.registers.length() == 0 {
        offname = "offset"
    }
    for r in ri.registers {
        regs += " " + config.reg_amounts.reg_string(r)
        if extra {
            regs += fmt::sprintf("(%d)", r)
        }
    }
    if extra {
        regs += fmt::sprintf(" | #I=%d, #F=%d", config.reg_amounts.int_regs, config.reg_amounts.float_regs)
    }
    return fmt::sprintf("%s } %s: %d typ: %v", regs, offname, ri.offset_field, ri.type)
}

// ABIParamResultInfo.string method renders an ABIParamResultInfo in human-readable
// form, suitable for debugging or unit testing.
export function (ri: &ABIParamResultInfo).string() -> string {
    let mutable res = ""
    for (k, p) in ri.inparams {
        res += fmt::sprintf("IN %d: %s\n", k, p.to_string(ri.config_field, false))
    }
    for (k, r) in ri.outparams {
        res += fmt::sprintf("OUT %d: %s\n", k, r.to_string(ri.config_field, false))
    }
    res += fmt::sprintf("offsetToSpillArea: %d spillAreaSize: %d", ri.offset_to_spill_area, ri.spill_area_size_field)
    return res
}

// AssignState holds intermediate state during the register assigning process
// for a given function signature.
struct AssignState {
    r_total: RegAmounts,
    r_used: RegAmounts,
    stack_offset: int64,
    spill_offset: int64,
}

// align returns a rounded up to t's alignment.
function align(a: int64, mutable t: &types::Type) -> int64 {
    return align_to(a, t.alignment() as uint8 as integer)
}

// align_to returns a rounded up to t, where t must be 0 or a power of 2.
function align_to(a: int64, t: integer) -> int64 {
    if t == 0 {
        return a
    }
    return types::round_up(a, t as int64)
}

// next_slot allocates the next available slot for typ.
function next_slot(mutable offsetp: &int64, mutable typ: &types::Type) -> int64 {
    let offset = align(*offsetp, typ)
    *offsetp = offset + typ.size()
    return offset
}

// AssignState.allocate_regs returns an ordered list of register indices for a parameter or result
// that we've just determined to be register-assignable. The number of registers
// needed is assumed to be stored in state.pUsed.
function (mutable state: &AssignState).allocate_regs(mutable regs: [RegIndex], mutable t: &types::Type) -> [RegIndex] {
    if t.size() == 0 {
        return regs
    }
    let mutable ri = state.r_used.int_regs
    let mutable rf = state.r_used.float_regs
    if t.is_scalar() or t.is_ptr_shaped() or t.is_simd() {
        if t.is_complex() {
            regs = regs.appending_all([(rf + state.r_total.int_regs) as RegIndex, (rf + 1 + state.r_total.int_regs) as RegIndex])
            rf += 2
        } else if t.is_float() or t.is_simd() {
            regs = regs.appending((rf + state.r_total.int_regs) as RegIndex)
            rf += 1
        } else {
            let n = ((t.size() as integer) + types::reg_size - 1) / types::reg_size
            {
                let mutable i = 0
                while i < n {
                    regs = regs.appending(ri as RegIndex)
                    ri += 1
                    i += 1
                }
            }
        }
        state.r_used.int_regs = ri
        state.r_used.float_regs = rf
        return regs
    } else {
        let typ = t.kind()
        when typ is {
            types::TARRAY => {
                {
                    let mutable i = 0 as int64
                    while i < t.num_elem() {
                        regs = state.allocate_regs(regs, t.elem())
                        i += 1
                    }
                }
                return regs
            }
            types::TSTRUCT => {
                for f in t.fields() {
                    regs = state.allocate_regs(regs, f.type)
                }
                return regs
            }
            types::TSLICE => {
                return state.allocate_regs(regs, synth_slice)
            }
            types::TSTRING => {
                return state.allocate_regs(regs, synth_string)
            }
            types::TINTER => {
                return state.allocate_regs(regs, synth_iface)
            }
        }
    }
    base::fatalf("was not expecting type %s", t)
    panic("unreachable")
}

// synth_once ensures that we only create the synth* fake types once.
let mutable synth_once = sync::Once {}

// synthSlice, synthString, and syncIface are synthesized struct types
// meant to capture the underlying implementations of string/slice/interface.
let mutable synth_slice: &types::Type = nil

let mutable synth_string: &types::Type = nil

let mutable synth_iface: &types::Type = nil

// setup performs setup for the register assignment utilities, manufacturing
// a small set of synthesized types that we'll need along the way.
function setup() {
    synth_once.do(function() {
        let fname = types::builtin_pkg.lookup
        let nxp = src::no_x_pos
        let bp = types::new_ptr(types::types[types::TUINT8])
        let it = types::types[types::TINT]
        synth_slice = types::new_struct([types::new_field(nxp, fname("ptr"), bp), types::new_field(nxp, fname("len"), it), types::new_field(nxp, fname("cap"), it)])
        types::calc_struct_size(synth_slice)
        synth_string = types::new_struct([types::new_field(nxp, fname("data"), bp), types::new_field(nxp, fname("len"), it)])
        types::calc_struct_size(synth_string)
        let unsp = types::types[types::TUNSAFEPTR]
        synth_iface = types::new_struct([types::new_field(nxp, fname("f1"), unsp), types::new_field(nxp, fname("f2"), unsp)])
        types::calc_struct_size(synth_iface)
    })
}

// AssignState.assign_param processes a given receiver, param, or result
// of field f to determine whether it can be register assigned.
// The result of the analysis is recorded in the result
// ABIParamResultInfo held in 'state'.
function (mutable state: &AssignState).assign_param(typ: &types::Type, name: &ir::Name, is_result: boolean) -> ABIParamAssignment {
    let registers = state.try_alloc_regs(typ)
    let mutable offset: int64 = -1
    if registers == nil {
        offset = next_slot(&state.stack_offset, typ)
    } else if not is_result {
        offset = next_slot(&state.spill_offset, typ)
    }
    return ABIParamAssignment { type: typ, name: name, registers: registers, offset_field: offset as int32 }
}

// AssignState.try_alloc_regs attempts to allocate registers to represent a
// parameter of the given type. If unsuccessful, it returns nil.
function (mutable state: &AssignState).try_alloc_regs(mutable typ: &types::Type) -> [RegIndex] {
    if typ.size() == 0 {
        return nil
    }
    let (int_regs, float_regs) = typ.registers()
    if int_regs as integer > state.r_total.int_regs - state.r_used.int_regs or float_regs as integer > state.r_total.float_regs - state.r_used.float_regs {
        return nil
    }
    let regs = ([RegIndex])::with_capacity((int_regs as integer) + (float_regs as integer))
    return state.allocate_regs(regs, typ)
}

// ABIParamAssignment.compute_padding returns a list of "post element" padding values in
// the case where we have a structure being passed in registers. Given
// a param assignment corresponding to a struct, it returns a list
// containing padding values for each field, e.g. the Kth element in
// the list is the amount of padding between field K and the following
// field. For things that are not structs (or structs without padding)
// it returns a list of zeros. Example:
// type small struct {
// x uint16
// y uint8
// z int32
// w int32
// }
// For this struct we would return a list [0, 1, 0, 0], meaning that
// we have one byte of padding after the second field, and no bytes of
// padding after any of the other fields. Input parameter "storage" is
// a slice with enough capacity to accommodate padding elements for
// the architected register set in question.
export function (mutable pa: &ABIParamAssignment).compute_padding(storage: [uint64]) -> [uint64] {
    let nr = pa.registers.length()
    let mutable padding = storage[..<nr]
    padding.clear()
    if pa.type.kind() != types::TSTRUCT or nr == 0 {
        return padding
    }
    let mutable types = ([&types::Type])::with_capacity(nr)
    types = append_param_types(types, pa.type)
    if types.length() != nr {
        panic("internal error")
    }
    let (offsets, _) = append_param_offsets([], 0, pa.type)
    for (idx, t) in types {
        let ts = t.size()
        let off = offsets[idx] + ts
        if idx < types.length() - 1 {
            let noff = offsets[idx + 1]
            if noff != off {
                padding[idx] = (noff - off) as uint64
            }
        }
    }
    return padding
}
