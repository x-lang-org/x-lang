// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/op.go
module ssa

import cmd.compile.internal.abi
import cmd.compile.internal.base
import cmd.compile.internal.ir
import cmd.compile.internal.types
import cmd.internal.obj
import fmt
import internal.abi as rtabi
import strings
import unsafe as _

// An Op encodes the specific operation that a Value performs.
// Opcodes' semantics can be modified by the type and aux fields of the Value.
// For instance, OpAdd can be 32 or 64 bit, signed or unsigned, float or complex, depending on Value.Type.
// Semantics of each op are described in the opcode files in _gen/*Ops.go.
// There is one file for generic (architecture-independent) ops and one file
// for each architecture.
export type Op = int32

struct OpInfo {
    name: string,
    reg: RegInfo,
    aux_type: AuxType,
    arg_len: int32,
    asm: obj::As,
    generic: boolean,
    rematerializeable: boolean,
    commutative: boolean,
    result_in_arg0: boolean,
    result_not_in_args: boolean,
    clobber_flags: boolean,
    need_int_temp: boolean,
    call: boolean,
    tail_call: boolean,
    nil_check: boolean,
    fault_on_nil_arg0: boolean,
    fault_on_nil_arg1: boolean,
    uses_scratch: boolean,
    has_side_effects: boolean,
    zero_width: boolean,
    unsafe_point: boolean,
    fixed_reg: boolean,
    early_ok: boolean,
    addr_sink_arg0: boolean,
    addr_sink_arg1: boolean,
    sym_effect: SymEffect,
    scale: uint8,
}

struct InputInfo {
    idx: integer,
    regs: RegMask,
}

struct OutputInfo {
    idx: integer,
    regs: RegMask,
}

struct RegInfo {
    inputs: [InputInfo],
    clobbers: RegMask,
    clobbers_arg0: boolean,
    clobbers_arg1: boolean,
    outputs: [OutputInfo],
}

export function (r: &RegInfo).string() -> string {
    let mutable s = ""
    s += "INS:\n"
    for i in r.inputs {
        let mutable mask = fmt::sprintf("%64b", i.regs)
        mask = strings::replace_all(mask, "0", ".")
        s += fmt::sprintf("%2d |%s|\n", i.idx, mask)
    }
    s += "OUTS:\n"
    for i in r.outputs {
        let mutable mask = fmt::sprintf("%64b", i.regs)
        mask = strings::replace_all(mask, "0", ".")
        s += fmt::sprintf("%2d |%s|\n", i.idx, mask)
    }
    s += "CLOBBERS:\n"
    let mutable mask = fmt::sprintf("%64b", r.clobbers)
    mask = strings::replace_all(mask, "0", ".")
    s += fmt::sprintf("   |%s|\n", mask)
    return s
}

type AuxType = int8

export struct AuxNameOffset {
    export name: &ir::Name,
    export offset: int64,
}

export function (a: &AuxNameOffset).can_be_an_ssa_aux() {
}

export function (mutable a: &AuxNameOffset).string() -> string {
    return fmt::sprintf("%s+%d", a.name.sym().name, a.offset)
}

export function (mutable a: &AuxNameOffset).frame_offset() -> int64 {
    return a.name.frame_offset() + a.offset
}

export struct AuxCall {
    export fn: &obj::LSym,
    reg_field: &RegInfo,
    abi_info_field: &abi::ABIParamResultInfo,
}

// AuxCall.reg returns the regInfo for a given call, combining the derived in/out register masks
// with the machine-specific register information in the input i.  (The machine-specific
// regInfo is much handier at the call site than it is when the AuxCall is being constructed,
// therefore do this lazily).
// TODO: there is a Clever Hack that allows pre-generation of a small-ish number of the slices
// of inputInfo and outputInfo used here, provided that we are willing to reorder the inputs
// and outputs from calls, so that all integer registers come first, then all floating registers.
// At this point (active development of register ABI) that is very premature,
// but if this turns out to be a cost, we could do it.
export function (mutable a: &AuxCall).reg(i: &RegInfo, c: &Config) -> &RegInfo {
    if not a.reg_field.clobbers.empty() {
        return a.reg_field
    }
    if a.abi_info_field.in_registers_used() + a.abi_info_field.out_registers_used() == 0 {
        a.reg_field = i
        return a.reg_field
    }
    let mutable k = i.inputs.length()
    for p in a.abi_info_field.in_params() {
        for r in p.registers {
            let m = arch_reg_for_abi_reg(r, c)
            a.reg_field.inputs = a.reg_field.inputs.appending(InputInfo { idx: k, regs: reg_mask_at(m as Register_inner) })
            k += 1
        }
    }
    a.reg_field.inputs = a.reg_field.inputs.extend(i.inputs)
    k = i.outputs.length()
    for p in a.abi_info_field.out_params() {
        for r in p.registers {
            let m = arch_reg_for_abi_reg(r, c)
            a.reg_field.outputs = a.reg_field.outputs.appending(OutputInfo { idx: k, regs: reg_mask_at(m as Register_inner) })
            k += 1
        }
    }
    a.reg_field.outputs = a.reg_field.outputs.extend(i.outputs)
    a.reg_field.clobbers = i.clobbers
    return a.reg_field
}

export function (mutable a: &AuxCall).abi() -> &abi::ABIConfig {
    return a.abi_info_field.config()
}

export function (a: &AuxCall).abi_info() -> &abi::ABIParamResultInfo {
    return a.abi_info_field
}

export function (mutable a: &AuxCall).result_reg(c: &Config) -> &RegInfo {
    if a.abi_info_field.out_registers_used() == 0 {
        return a.reg_field
    }
    if a.reg_field.inputs.length() > 0 {
        return a.reg_field
    }
    let mutable k = 0
    for p in a.abi_info_field.out_params() {
        for r in p.registers {
            let m = arch_reg_for_abi_reg(r, c)
            a.reg_field.inputs = a.reg_field.inputs.appending(InputInfo { idx: k, regs: reg_mask_at(m as Register_inner) })
            k += 1
        }
    }
    return a.reg_field
}

//go:linkname arch_reg_for_abi_reg cmd/compile/internal/ssa.archRegForAbiReg
// For ABI register index r, returns the (dense) register number used in
// SSA backend.
function arch_reg_for_abi_reg(r: abi::RegIndex, c: &Config) -> uint8 {
    let mutable m: int8 = 0
    if r as integer < c.int_param_regs.length() {
        m = c.int_param_regs[r]
    } else {
        m = c.float_param_regs[(r as integer) - c.int_param_regs.length()]
    }
    return m as uint8
}

//go:linkname obj_reg_for_abi_reg cmd/compile/internal/ssa.ObjRegForAbiReg
// For ABI register index r, returns the register number used in the obj
// package (assembler).
export function obj_reg_for_abi_reg(r: abi::RegIndex, c: &Config) -> int16 {
    let m = arch_reg_for_abi_reg(r, c)
    return c.registers[m].obj_num_field
}

// AuxCall.arg_width returns the amount of stack needed for all the inputs
// and outputs of a function or method, including ABI-defined parameter
// slots and ABI-defined spill slots for register-resident parameters.
// The name is taken from the types package's ArgWidth(<function type>),
// which predated changes to the ABI; this version handles those changes.
export function (mutable a: &AuxCall).arg_width() -> int64 {
    return a.abi_info_field.arg_width()
}

// AuxCall.param_assignment_for_result returns the ABI Parameter assignment for result which (indexed 0, 1, etc).
export function (mutable a: &AuxCall).param_assignment_for_result(which: int64) -> &abi::ABIParamAssignment {
    return a.abi_info_field.out_param(which as integer)
}

// AuxCall.offset_of_result returns the SP offset of result which (indexed 0, 1, etc).
export function (mutable a: &AuxCall).offset_of_result(which: int64) -> int64 {
    let n = a.abi_info_field.out_param(which as integer).offset() as int64
    return n
}

// AuxCall.offset_of_arg returns the SP offset of argument which (indexed 0, 1, etc).
// If the call is to a method, the receiver is the first argument (i.e., index 0)
export function (mutable a: &AuxCall).offset_of_arg(which: int64) -> int64 {
    let n = a.abi_info_field.in_param(which as integer).offset() as int64
    return n
}

// AuxCall.regs_of_result returns the register(s) used for result which (indexed 0, 1, etc).
export function (mutable a: &AuxCall).regs_of_result(which: int64) -> [abi::RegIndex] {
    return a.abi_info_field.out_param(which as integer).registers
}

// AuxCall.regs_of_arg returns the register(s) used for argument which (indexed 0, 1, etc).
// If the call is to a method, the receiver is the first argument (i.e., index 0)
export function (mutable a: &AuxCall).regs_of_arg(which: int64) -> [abi::RegIndex] {
    return a.abi_info_field.in_param(which as integer).registers
}

// AuxCall.name_of_result returns the ir.Name of result which (indexed 0, 1, etc).
export function (mutable a: &AuxCall).name_of_result(which: int64) -> &ir::Name {
    return a.abi_info_field.out_param(which as integer).name
}

// AuxCall.type_of_result returns the type of result which (indexed 0, 1, etc).
export function (mutable a: &AuxCall).type_of_result(which: int64) -> &types::Type {
    return a.abi_info_field.out_param(which as integer).type
}

// AuxCall.type_of_arg returns the type of argument which (indexed 0, 1, etc).
// If the call is to a method, the receiver is the first argument (i.e., index 0)
export function (mutable a: &AuxCall).type_of_arg(which: int64) -> &types::Type {
    return a.abi_info_field.in_param(which as integer).type
}

// AuxCall.size_of_result returns the size of result which (indexed 0, 1, etc).
export function (mutable a: &AuxCall).size_of_result(which: int64) -> int64 {
    return a.type_of_result(which).size()
}

// AuxCall.size_of_arg returns the size of argument which (indexed 0, 1, etc).
// If the call is to a method, the receiver is the first argument (i.e., index 0)
export function (mutable a: &AuxCall).size_of_arg(which: int64) -> int64 {
    return a.type_of_arg(which).size()
}

// AuxCall.n_results returns the number of results.
export function (mutable a: &AuxCall).n_results() -> int64 {
    return a.abi_info_field.out_params().length() as int64
}

// AuxCall.late_expansion_result_type returns the result type (including trailing mem)
// for a call that will be expanded later in the SSA phase.
export function (mutable a: &AuxCall).late_expansion_result_type() -> &types::Type {
    let mutable tys: [&types::Type] = nil
    {
        let mutable i = 0 as int64
        while i < a.n_results() {
            tys = tys.appending(a.type_of_result(i))
            i += 1
        }
    }
    tys = tys.appending(types::type_mem)
    return types::new_results(tys)
}

// AuxCall.n_args returns the number of arguments (including receiver, if there is one).
export function (mutable a: &AuxCall).n_args() -> int64 {
    return a.abi_info_field.in_params().length() as int64
}

// AuxCall.string returns "AuxCall{<fn>}"
export function (a: &AuxCall).string() -> string {
    let mutable fn: string = ""
    if a.fn == nil {
        fn = "AuxCall{nil"
    } else {
        fn = fmt::sprintf("AuxCall{%v", a.fn)
    }
    return fn + "}"
}

//go:linkname static_aux_call cmd/compile/internal/ssa.StaticAuxCall
// static_aux_call returns an AuxCall for a static call.
export function static_aux_call(sym: &obj::LSym, mutable param_result_info: &abi::ABIParamResultInfo) -> &AuxCall {
    if param_result_info == nil {
        panic(fmt::errorf("Nil paramResultInfo, sym=%v", sym))
    }
    let mutable reg: &RegInfo = nil
    if param_result_info.in_registers_used() + param_result_info.out_registers_used() > 0 {
        reg = &RegInfo {}
    }
    return &AuxCall { fn: sym, abi_info_field: param_result_info, reg_field: reg }
}

//go:linkname interface_aux_call cmd/compile/internal/ssa.InterfaceAuxCall
// interface_aux_call returns an AuxCall for an interface call.
export function interface_aux_call(mutable param_result_info: &abi::ABIParamResultInfo) -> &AuxCall {
    let mutable reg: &RegInfo = nil
    if param_result_info.in_registers_used() + param_result_info.out_registers_used() > 0 {
        reg = &RegInfo {}
    }
    return &AuxCall { fn: nil, abi_info_field: param_result_info, reg_field: reg }
}

//go:linkname closure_aux_call cmd/compile/internal/ssa.ClosureAuxCall
// closure_aux_call returns an AuxCall for a closure call.
export function closure_aux_call(mutable param_result_info: &abi::ABIParamResultInfo) -> &AuxCall {
    let mutable reg: &RegInfo = nil
    if param_result_info.in_registers_used() + param_result_info.out_registers_used() > 0 {
        reg = &RegInfo {}
    }
    return &AuxCall { fn: nil, abi_info_field: param_result_info, reg_field: reg }
}

export function (&AuxCall).can_be_an_ssa_aux() {
}

//go:linkname own_aux_call cmd/compile/internal/ssa.OwnAuxCall
// own_aux_call returns a function's own AuxCall.
export function own_aux_call(fn: &obj::LSym, mutable param_result_info: &abi::ABIParamResultInfo) -> &AuxCall {
    let mutable reg: &RegInfo = nil
    if param_result_info.in_registers_used() + param_result_info.out_registers_used() > 0 {
        reg = &RegInfo {}
    }
    return &AuxCall { fn: fn, abi_info_field: param_result_info, reg_field: reg }
}

const AUX_NONE: AuxType = 0

const AUX_BOOL: AuxType = 1

const AUX_INT8: AuxType = 2

const AUX_INT16: AuxType = 3

const AUX_INT32: AuxType = 4

const AUX_INT64: AuxType = 5

const AUX_INT128: AuxType = 6

const AUX_U_INT8: AuxType = 7

const AUX_FLOAT32: AuxType = 8

const AUX_FLOAT64: AuxType = 9

const AUX_FLAG_CONSTANT: AuxType = 10

const AUX_C_COP: AuxType = 11

const AUX_NAME_OFFSET_INT8: AuxType = 12

const AUX_STRING: AuxType = 13

const AUX_SYM: AuxType = 14

const AUX_SYM_OFF: AuxType = 15

const AUX_SYM_VAL_AND_OFF: AuxType = 16

const AUX_TYP: AuxType = 17

const AUX_TYP_SIZE: AuxType = 18

const AUX_CALL: AuxType = 19

const AUX_CALL_OFF: AuxType = 20

const AUX_PANIC_BOUNDS_C: AuxType = 21

const AUX_PANIC_BOUNDS_CC: AuxType = 22

// architecture specific aux types
const AUX_ARM64_BIT_FIELD: AuxType = 23

const AUX_ARM64_CONDITIONAL_PARAMS: AuxType = 24

const AUX_S390_X_ROTATE_PARAMS: AuxType = 25

const AUX_S390_XCC_MASK: AuxType = 26

const AUX_S390_XCC_MASK_INT8: AuxType = 27

const AUX_S390_XCC_MASK_UINT8: AuxType = 28

const AUX_SIZE_AND_ALIGN: AuxType = 29

// A SymEffect describes the effect that an SSA Value has on the variable
// identified by the symbol in its Aux field.
export type SymEffect = int8

export const SYM_READ: SymEffect = 1

export const SYM_WRITE: SymEffect = 2

export const SYM_ADDR: SymEffect = 4

export const SYM_RD_WR = SYM_READ | SYM_WRITE

export const SYM_NONE: SymEffect = 0

// A Sym represents a symbolic offset from a base register.
// Currently a Sym can be one of 3 things:
// - a *ir.Name, for an offset from SP (the stack pointer)
// - a *obj.LSym, for an offset from SB (the global pointer)
// - nil, for no offset
export interface Sym extends Aux {
    function can_be_an_ssa_sym()
}

// A ValAndOff is used by the several opcodes. It holds
// both a value and a pointer offset.
// A ValAndOff is intended to be encoded into an AuxInt field.
// The zero ValAndOff encodes a value of 0 and an offset of 0.
// The high 32 bits hold a value.
// The low 32 bits hold a pointer offset.
export type ValAndOff = int64

export function (x: ValAndOff).val() -> int32 {
    return ((x as int64) >> 32) as int32
}

export function (x: ValAndOff).val64() -> int64 {
    return (x as int64) >> 32
}

export function (x: ValAndOff).val16() -> int16 {
    return ((x as int64) >> 32) as int16
}

export function (x: ValAndOff).val8() -> int8 {
    return ((x as int64) >> 32) as int8
}

export function (x: ValAndOff).off64() -> int64 {
    return x as int32 as int64
}

export function (x: ValAndOff).off() -> int32 {
    return x as int32
}

export function (x: ValAndOff).string() -> string {
    return fmt::sprintf("val=%d,off=%d", x.val(), x.off())
}

//go:linkname valid_val cmd/compile/internal/ssa.validVal
// valid_val reports whether the value can be used
// as an argument to makeValAndOff.
function valid_val(val: int64) -> boolean {
    return val == val as int32 as int64
}

//go:linkname make_val_and_off cmd/compile/internal/ssa.makeValAndOff
function make_val_and_off(val: int32, off: int32) -> ValAndOff {
    return (((val as int64) << 32) + (off as uint32 as int64)) as ValAndOff
}

function (x: ValAndOff).can_add32(off: int32) -> boolean {
    let newoff = x.off64() + (off as int64)
    return newoff == newoff as int32 as int64
}

function (x: ValAndOff).can_add64(off: int64) -> boolean {
    let newoff = x.off64() + off
    return newoff == newoff as int32 as int64
}

function (x: ValAndOff).add_offset32(off: int32) -> ValAndOff {
    if not x.can_add32(off) {
        panic("invalid ValAndOff.addOffset32")
    }
    return make_val_and_off(x.val(), x.off() + off)
}

function (x: ValAndOff).add_offset64(off: int64) -> ValAndOff {
    if not x.can_add64(off) {
        panic("invalid ValAndOff.addOffset64")
    }
    return make_val_and_off(x.val(), x.off() + (off as int32))
}

// Int128 is a type that stores a 128-bit constant.
// The only allowed constant right now is 0, so we can cheat quite a bit.
type Int128 = int64

export type BoundsKind = uint8

export const BOUNDS_INDEX: BoundsKind = 0

export const BOUNDS_INDEX_U: BoundsKind = 1

export const BOUNDS_SLICE_ALEN: BoundsKind = 2

export const BOUNDS_SLICE_ALEN_U: BoundsKind = 3

export const BOUNDS_SLICE_ACAP: BoundsKind = 4

export const BOUNDS_SLICE_ACAP_U: BoundsKind = 5

export const BOUNDS_SLICE_B: BoundsKind = 6

export const BOUNDS_SLICE_BU: BoundsKind = 7

export const BOUNDS_SLICE3_ALEN: BoundsKind = 8

export const BOUNDS_SLICE3_ALEN_U: BoundsKind = 9

export const BOUNDS_SLICE3_ACAP: BoundsKind = 10

export const BOUNDS_SLICE3_ACAP_U: BoundsKind = 11

export const BOUNDS_SLICE3_B: BoundsKind = 12

export const BOUNDS_SLICE3_BU: BoundsKind = 13

export const BOUNDS_SLICE3_C: BoundsKind = 14

export const BOUNDS_SLICE3_CU: BoundsKind = 15

export const BOUNDS_CONVERT: BoundsKind = 16

export const BOUNDS_KIND_COUNT: BoundsKind = 17

// Returns the bounds error code needed by the runtime, and
// whether the x field is signed.
export function (b: BoundsKind).code() -> (rtabi::BoundsErrorCode, boolean) {
    when b is {
        BOUNDS_INDEX => {
            return (rtabi::BOUNDS_INDEX, true)
        }
        BOUNDS_INDEX_U => {
            return (rtabi::BOUNDS_INDEX, false)
        }
        BOUNDS_SLICE_ALEN => {
            return (rtabi::BOUNDS_SLICE_ALEN, true)
        }
        BOUNDS_SLICE_ALEN_U => {
            return (rtabi::BOUNDS_SLICE_ALEN, false)
        }
        BOUNDS_SLICE_ACAP => {
            return (rtabi::BOUNDS_SLICE_ACAP, true)
        }
        BOUNDS_SLICE_ACAP_U => {
            return (rtabi::BOUNDS_SLICE_ACAP, false)
        }
        BOUNDS_SLICE_B => {
            return (rtabi::BOUNDS_SLICE_B, true)
        }
        BOUNDS_SLICE_BU => {
            return (rtabi::BOUNDS_SLICE_B, false)
        }
        BOUNDS_SLICE3_ALEN => {
            return (rtabi::BOUNDS_SLICE3_ALEN, true)
        }
        BOUNDS_SLICE3_ALEN_U => {
            return (rtabi::BOUNDS_SLICE3_ALEN, false)
        }
        BOUNDS_SLICE3_ACAP => {
            return (rtabi::BOUNDS_SLICE3_ACAP, true)
        }
        BOUNDS_SLICE3_ACAP_U => {
            return (rtabi::BOUNDS_SLICE3_ACAP, false)
        }
        BOUNDS_SLICE3_B => {
            return (rtabi::BOUNDS_SLICE3_B, true)
        }
        BOUNDS_SLICE3_BU => {
            return (rtabi::BOUNDS_SLICE3_B, false)
        }
        BOUNDS_SLICE3_C => {
            return (rtabi::BOUNDS_SLICE3_C, true)
        }
        BOUNDS_SLICE3_CU => {
            return (rtabi::BOUNDS_SLICE3_C, false)
        }
        BOUNDS_CONVERT => {
            return (rtabi::BOUNDS_CONVERT, false)
        }
        _ => {
            base::fatalf("bad bounds kind %d", b)
            return (0, false)
        }
    }
}

// Arm64BitField is the GO type of ARM64BitField auxInt.
// if x is an ARM64BitField, then width=x&0xff, lsb=(x>>8)&0xff, and
// width+lsb<64 for 64-bit variant, width+lsb<32 for 32-bit variant.
// the meaning of width and lsb are instruction-dependent.
type Arm64BitField = int16

// Arm64ConditionalParams is the GO type of ARM64ConditionalParams auxInt.
struct Arm64ConditionalParams {
    cond_field: Op,
    nzcv_field: uint8,
    const_value_field: uint8,
    ind: boolean,
}
