// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/reflect/abi.go
module reflect

import internal.abi
import internal.goarch
import unsafe

//go:linkname int_arg_regs reflect.intArgRegs
let int_arg_regs = abi::INT_ARG_REGS

//go:linkname float_arg_regs reflect.floatArgRegs
let float_arg_regs = abi::FLOAT_ARG_REGS

//go:linkname float_reg_size reflect.floatRegSize
let float_reg_size = abi::EFFECTIVE_FLOAT_REG_SIZE as uintptr

// AbiStep represents an ABI "instruction." Each instruction
// describes one part of how to translate between a Go value
// in memory and a call frame.
struct AbiStep {
    kind: AbiStepKind,
    offset: uintptr,
    size: uintptr,
    stk_off: uintptr,
    ireg: integer,
    freg: integer,
}

// AbiStepKind is the "op-code" for an abiStep instruction.
type AbiStepKind = integer

const ABI_STEP_BAD: AbiStepKind = 0

const ABI_STEP_STACK: AbiStepKind = 1

const ABI_STEP_INT_REG: AbiStepKind = 2

const ABI_STEP_POINTER: AbiStepKind = 3

const ABI_STEP_FLOAT_REG: AbiStepKind = 4

// AbiSeq represents a sequence of ABI instructions for copying
// from a series of reflect.Values to a call frame (for call arguments)
// or vice-versa (for call results).
// An abiSeq should be populated by calling its addArg method.
struct AbiSeq {
    steps: [AbiStep],
    value_start: [integer],
    stack_bytes: uintptr,
    iregs: integer,
    fregs: integer,
}

function (a: &AbiSeq).dump() {
    for (i, p) in a.steps {
        println("part", i, p.kind, p.offset, p.size, p.stk_off, p.ireg, p.freg)
    }
    print("values ")
    for i in a.value_start {
        print(i, " ")
    }
    println()
    println("stack", a.stack_bytes)
    println("iregs", a.iregs)
    println("fregs", a.fregs)
}

// AbiSeq.steps_for_value returns the ABI instructions for translating
// the i'th Go argument or return value represented by this
// abiSeq to the Go ABI.
function (a: &AbiSeq).steps_for_value(i: integer) -> [AbiStep] {
    let s = a.value_start[i]
    let mutable e: integer = 0
    if i == a.value_start.length() - 1 {
        e = a.steps.length()
    } else {
        e = a.value_start[i + 1]
    }
    return a.steps[s..<e]
}

// AbiSeq.add_arg extends the abiSeq with a new Go value of type t.
// If the value was stack-assigned, returns the single
// abiStep describing that translation, and nil otherwise.
function (mutable a: &AbiSeq).add_arg(mutable t: &abi::Type) -> &AbiStep {
    let p_start = a.steps.length()
    a.value_start = a.value_start.appending(p_start)
    if t.size() == 0 {
        a.stack_bytes = align(a.stack_bytes, t.align() as uintptr)
        return nil
    }
    let a_old = *a
    if not a.reg_assign(t, 0) {
        *a = a_old
        a.stack_assign(t.size(), t.align() as uintptr)
        return &a.steps[a.steps.length() - 1]
    }
    return nil
}

// AbiSeq.add_rcvr extends the abiSeq with a new method call
// receiver according to the interface calling convention.
// If the receiver was stack-assigned, returns the single
// abiStep describing that translation, and nil otherwise.
// Returns true if the receiver is a pointer.
function (mutable a: &AbiSeq).add_rcvr(mutable rcvr: &abi::Type) -> (&AbiStep, boolean) {
    a.value_start = a.value_start.appending(a.steps.length())
    let mutable ok: boolean = false
    let mutable ptr: boolean = false
    if not rcvr.is_direct_iface() or rcvr.pointers() {
        ok = a.assign_int_n(0, goarch::PTR_SIZE, 1, 0b1)
        ptr = true
    } else {
        ok = a.assign_int_n(0, goarch::PTR_SIZE, 1, 0b0)
        ptr = false
    }
    if not ok {
        a.stack_assign(goarch::PTR_SIZE, goarch::PTR_SIZE)
        return (&a.steps[a.steps.length() - 1], ptr)
    }
    return (nil, ptr)
}

// AbiSeq.reg_assign attempts to reserve argument registers for a value of
// type t, stored at some offset.
// It returns whether or not the assignment succeeded, but
// leaves any changes it made to a.steps behind, so the caller
// must undo that work by adjusting a.steps if it fails.
// This method along with the assign* methods represent the
// complete register-assignment algorithm for the Go ABI.
function (mutable a: &AbiSeq).reg_assign(mutable t: &abi::Type, offset: uintptr) -> boolean {
    when t.kind() as Kind is {
        UNSAFE_POINTER | POINTER | CHAN | MAP | FUNC => {
            return a.assign_int_n(offset, t.size(), 1, 0b1)
        }
        BOOL | INT | UINT | INT8 | UINT8 | INT16 | UINT16 | INT32 | UINT32 | UINTPTR => {
            return a.assign_int_n(offset, t.size(), 1, 0b0)
        }
        INT64 | UINT64 => {
            when goarch::PTR_SIZE is {
                4 => {
                    return a.assign_int_n(offset, 4, 2, 0b0)
                }
                8 => {
                    return a.assign_int_n(offset, 8, 1, 0b0)
                }
            }
        }
        FLOAT32 | FLOAT64 => {
            return a.assign_float_n(offset, t.size(), 1)
        }
        COMPLEX64 => {
            return a.assign_float_n(offset, 4, 2)
        }
        COMPLEX128 => {
            return a.assign_float_n(offset, 8, 2)
        }
        STRING => {
            return a.assign_int_n(offset, goarch::PTR_SIZE, 2, 0b01)
        }
        INTERFACE => {
            return a.assign_int_n(offset, goarch::PTR_SIZE, 2, 0b10)
        }
        SLICE => {
            return a.assign_int_n(offset, goarch::PTR_SIZE, 3, 0b001)
        }
        ARRAY => {
            let tt = t as unsafe::Pointer as &ArrayType
            when tt.len is {
                0 => {
                    return true
                }
                1 => {
                    return a.reg_assign(tt.elem, offset)
                }
                _ => {
                    return false
                }
            }
        }
        STRUCT => {
            let mutable st = t as unsafe::Pointer as &StructType
            for i in 0..<st.struct_type.fields.length() {
                let f = &st.struct_type.fields[i]
                if not a.reg_assign(f.typ, offset + f.offset) {
                    return false
                }
            }
            return true
        }
        _ => {
            print("t.Kind == ", t.kind(), "\n")
            panic("unknown type kind")
        }
    }
    panic("unhandled register assignment path")
}

// AbiSeq.assign_int_n assigns n values to registers, each "size" bytes large,
// from the data at [offset, offset+n*size) in memory. Each value at
// [offset+i*size, offset+(i+1)*size) for i < n is assigned to the
// next n integer registers.
// Bit i in ptrMap indicates whether the i'th value is a pointer.
// n must be <= 8.
// Returns whether assignment succeeded.
function (mutable a: &AbiSeq).assign_int_n(offset: uintptr, size: uintptr, n: integer, ptr_map: uint8) -> boolean {
    if n > 8 or n < 0 {
        panic("invalid n")
    }
    if ptr_map != 0 and size != goarch::PTR_SIZE {
        panic("non-empty pointer map passed for non-pointer-size values")
    }
    if a.iregs + n > int_arg_regs {
        return false
    }
    {
        let mutable i = 0
        while i < n {
            let mutable kind = ABI_STEP_INT_REG
            if ptr_map & ((1 as uint8) << i) != 0 {
                kind = ABI_STEP_POINTER
            }
            a.steps = a.steps.appending(AbiStep { kind: kind, offset: offset + (i as uintptr) * size, size: size, ireg: a.iregs })
            a.iregs += 1
            i += 1
        }
    }
    return true
}

// AbiSeq.assign_float_n assigns n values to registers, each "size" bytes large,
// from the data at [offset, offset+n*size) in memory. Each value at
// [offset+i*size, offset+(i+1)*size) for i < n is assigned to the
// next n floating-point registers.
// Returns whether assignment succeeded.
function (mutable a: &AbiSeq).assign_float_n(offset: uintptr, size: uintptr, n: integer) -> boolean {
    if n < 0 {
        panic("invalid n")
    }
    if a.fregs + n > float_arg_regs or float_reg_size < size {
        return false
    }
    {
        let mutable i = 0
        while i < n {
            a.steps = a.steps.appending(AbiStep { kind: ABI_STEP_FLOAT_REG, offset: offset + (i as uintptr) * size, size: size, freg: a.fregs })
            a.fregs += 1
            i += 1
        }
    }
    return true
}

// AbiSeq.stack_assign reserves space for one value that is "size" bytes
// large with alignment "alignment" to the stack.
// Should not be called directly; use addArg instead.
function (mutable a: &AbiSeq).stack_assign(size: uintptr, alignment: uintptr) {
    a.stack_bytes = align(a.stack_bytes, alignment)
    a.steps = a.steps.appending(AbiStep { kind: ABI_STEP_STACK, offset: 0, size: size, stk_off: a.stack_bytes })
    a.stack_bytes += size
}

// AbiDesc describes the ABI for a function or method.
struct AbiDesc {
    call: AbiSeq,
    ret: AbiSeq,
    stack_call_args_size: uintptr,
    ret_offset: uintptr,
    spill: uintptr,
    stack_ptrs: &BitVector,
    in_reg_ptrs: abi::IntArgRegBitmap,
    out_reg_ptrs: abi::IntArgRegBitmap,
}

function (mutable a: &AbiDesc).dump() {
    println("ABI")
    println("call")
    a.call.dump()
    println("ret")
    a.ret.dump()
    println("stackCallArgsSize", a.stack_call_args_size)
    println("retOffset", a.ret_offset)
    println("spill", a.spill)
    print("inRegPtrs:")
    dump_ptr_bit_map(a.in_reg_ptrs)
    println()
    print("outRegPtrs:")
    dump_ptr_bit_map(a.out_reg_ptrs)
    println()
}

//go:linkname dump_ptr_bit_map reflect.dumpPtrBitMap
function dump_ptr_bit_map(mutable b: abi::IntArgRegBitmap) {
    {
        let mutable i = 0
        while i < int_arg_regs {
            let mutable x = 0
            if b.get(i) {
                x = 1
            }
            print(" ", x)
            i += 1
        }
    }
}

//go:linkname new_abi_desc reflect.newAbiDesc
function new_abi_desc(mutable t: &FuncType, rcvr: &abi::Type) -> AbiDesc {
    let mutable spill = 0 as uintptr
    let mutable stack_ptrs = &BitVector {}
    let mutable in_reg_ptrs = abi::IntArgRegBitmap::zero()
    let mutable in = AbiSeq {}
    if rcvr != nil {
        let (stk_step, is_ptr) = in.add_rcvr(rcvr)
        if stk_step != nil {
            if is_ptr {
                stack_ptrs.append(1)
            } else {
                stack_ptrs.append(0)
            }
        } else {
            spill += goarch::PTR_SIZE
        }
    }
    for (i, arg) in t.in_slice() {
        let stk_step = in.add_arg(arg)
        if stk_step != nil {
            add_type_bits(stack_ptrs, stk_step.stk_off, arg)
        } else {
            spill = align(spill, arg.align() as uintptr)
            spill += arg.size()
            for st in in.steps_for_value(i) {
                if st.kind == ABI_STEP_POINTER {
                    in_reg_ptrs.set(st.ireg)
                }
            }
        }
    }
    spill = align(spill, goarch::PTR_SIZE)
    let stack_call_args_size = in.stack_bytes
    let ret_offset = align(in.stack_bytes, goarch::PTR_SIZE)
    let mutable out_reg_ptrs = abi::IntArgRegBitmap::zero()
    let mutable out = AbiSeq {}
    out.stack_bytes = ret_offset
    for (i, res) in t.out_slice() {
        let stk_step = out.add_arg(res)
        if stk_step != nil {
            add_type_bits(stack_ptrs, stk_step.stk_off, res)
        } else {
            for st in out.steps_for_value(i) {
                if st.kind == ABI_STEP_POINTER {
                    out_reg_ptrs.set(st.ireg)
                }
            }
        }
    }
    out.stack_bytes -= ret_offset
    return AbiDesc {
        call: in,
        ret: out,
        stack_call_args_size: stack_call_args_size,
        ret_offset: ret_offset,
        spill: spill,
        stack_ptrs: stack_ptrs,
        in_reg_ptrs: in_reg_ptrs,
        out_reg_ptrs: out_reg_ptrs,
    }
}

//go:linkname int_from_reg reflect.intFromReg
// int_from_reg loads an argSize sized integer from reg and places it at to.
// argSize must be non-zero, fit in a register, and a power-of-two.
function int_from_reg(mutable r: &abi::RegArgs, reg: integer, arg_size: uintptr, to: unsafe::Pointer) {
    memmove(to, r.int_reg_arg_addr(reg, arg_size), arg_size)
}

//go:linkname int_to_reg reflect.intToReg
// int_to_reg loads an argSize sized integer and stores it into reg.
// argSize must be non-zero, fit in a register, and a power-of-two.
function int_to_reg(mutable r: &abi::RegArgs, reg: integer, arg_size: uintptr, from: unsafe::Pointer) {
    memmove(r.int_reg_arg_addr(reg, arg_size), from, arg_size)
}

//go:linkname float_from_reg reflect.floatFromReg
// float_from_reg loads a float value from its register representation in r.
// argSize must be 4 or 8.
function float_from_reg(mutable r: &abi::RegArgs, reg: integer, arg_size: uintptr, to: unsafe::Pointer) {
    when arg_size is {
        4 => {
            *(to as &float32) = arch_float32_from_reg(r.floats[reg])
        }
        8 => {
            *(to as &float) = *((&r.floats[reg]) as unsafe::Pointer as &float)
        }
        _ => {
            panic("bad argSize")
        }
    }
}

//go:linkname float_to_reg reflect.floatToReg
// float_to_reg stores a float value in its register representation in r.
// argSize must be either 4 or 8.
function float_to_reg(mutable r: &abi::RegArgs, reg: integer, arg_size: uintptr, from: unsafe::Pointer) {
    when arg_size is {
        4 => {
            r.floats[reg] = arch_float32_to_reg(*(from as &float32))
        }
        8 => {
            r.floats[reg] = *(from as &uint64)
        }
        _ => {
            panic("bad argSize")
        }
    }
}
