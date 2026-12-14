// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/rewrite.go
module ssa

import cmd.compile.internal.base
import cmd.compile.internal.ir
import cmd.compile.internal.logopt
import cmd.compile.internal.reflectdata
import cmd.compile.internal.rttype
import cmd.compile.internal.typecheck
import cmd.compile.internal.types
import cmd.internal.obj
import cmd.internal.obj.s390x
import cmd.internal.objabi
import cmd.internal.src
import encoding.binary
import fmt
import internal.buildcfg
import io
import math
import math.bits
import os
import path.filepath
import strings
import unsafe as _

type DeadValueChoice = boolean

const LEAVE_DEAD_VALUES: DeadValueChoice = false

const REMOVE_DEAD_VALUES = true

const REP_ZERO_THRESHOLD = 1408

const REP_MOVE_THRESHOLD = 1408

//go:linkname apply_rewrite cmd/compile/internal/ssa.applyRewrite
// deadcode indicates whether rewrite should try to remove any values that become dead.
function apply_rewrite(mutable f: &Func, rb: BlockRewriter, rv: ValueRewriter, deadcode: DeadValueChoice) {
    let mutable pending_lines = f.cached_line_starts
    pending_lines.clear()
    let mutable debug = f.pass.debug
    if debug > 1 {
        fmt::printf("%s: rewriting for %s\n", f.pass.name, f.name)
    }
    let mutable iters_limit = f.num_blocks()
    if iters_limit < 20 {
        iters_limit = 20
    }
    let mutable iters: integer = 0
    let mutable states: {string: boolean} = nil
    loop {
        if debug > 1 {
            fmt::printf("%s: iter %d\n", f.pass.name, iters)
        }
        let mutable change = false
        let mutable dead_change = false
        for b in f.blocks {
            let mutable b0: &Block = nil
            if debug > 1 {
                fmt::printf("%s: start block\n", f.pass.name)
                b0 = &Block {}
                *b0 = *b
                b0.succs = (nil as [Edge]).extend(b.succs)
            }
            for (i, c) in b.control_values() {
                while c.op == OP_COPY {
                    c = c.args[0]
                    b.replace_control(i, c)
                }
            }
            if rb(b) {
                change = true
                if debug > 1 {
                    fmt::printf("rewriting %s  ->  %s\n", b0.long_string(), b.long_string())
                }
            }
            for (j, v) in b.values {
                if debug > 1 {
                    fmt::printf("%s: consider %v\n", f.pass.name, v.long_string())
                }
                let mutable v0: &Value = nil
                if debug > 1 {
                    v0 = &Value {}
                    *v0 = *v
                    v0.args = (nil as [&Value]).extend(v.args)
                }
                if v.uses == 0 and v.removeable() {
                    if v.op != OP_INVALID and deadcode == REMOVE_DEAD_VALUES {
                        v.reset(OP_INVALID)
                        dead_change = true
                    }
                    continue
                }
                let mutable vchange = phielim_value(v)
                if vchange and debug > 1 {
                    fmt::printf("rewriting %s  ->  %s\n", v0.long_string(), v.long_string())
                }
                for (i, a) in v.args {
                    if a.op != OP_COPY {
                        continue
                    }
                    let mutable aa = copy_source(a)
                    v.set_arg(i, aa)
                    if a.pos.is_stmt() == src::POS_IS_STMT {
                        if aa.block == a.block and aa.pos.line() == a.pos.line() and aa.pos.is_stmt() != src::POS_NOT_STMT {
                            aa.pos = aa.pos.with_is_stmt()
                        } else if v.block == a.block and v.pos.line() == a.pos.line() and v.pos.is_stmt() != src::POS_NOT_STMT {
                            v.pos = v.pos.with_is_stmt()
                        } else {
                            pending_lines.set(a.pos, a.block.id as int32)
                        }
                        a.pos = a.pos.with_not_stmt()
                    }
                    vchange = true
                    while a.uses == 0 {
                        let b = a.args[0]
                        a.reset(OP_INVALID)
                        a = b
                    }
                }
                if vchange and debug > 1 {
                    fmt::printf("rewriting %s  ->  %s\n", v0.long_string(), v.long_string())
                }
                if rv(v) {
                    vchange = true
                    if v.pos.is_stmt() == src::POS_IS_STMT {
                        {
                            let k = next_good_statement_index(v, j, b)
                            if k != j {
                                v.pos = v.pos.with_not_stmt()
                                b.values[k].pos = b.values[k].pos.with_is_stmt()
                            }
                        }
                    }
                }
                change = change or vchange
                if vchange and debug > 1 {
                    fmt::printf("rewriting %s  ->  %s\n", v0.long_string(), v.long_string())
                }
            }
        }
        if not change and not dead_change {
            break
        }
        iters += 1
        if (iters > iters_limit or debug >= 2) and change {
            if states == nil {
                states = ({string: boolean})::new()
            }
            let h = f.rewrite_hash()
            {
                let (_, ok) = states[h]
                if ok {
                    if debug < 2 {
                        debug = 2
                        states = ({string: boolean})::new()
                    } else {
                        f.fatalf("rewrite cycle detected")
                    }
                }
            }
            states[h] = true
        }
    }
    for b in f.blocks {
        let mutable j = 0
        for (i, v) in b.values {
            let vl = v.pos
            if v.op == OP_INVALID {
                if v.pos.is_stmt() == src::POS_IS_STMT {
                    pending_lines.set(vl, b.id as int32)
                }
                f.free_value(v)
                continue
            }
            if v.pos.is_stmt() != src::POS_NOT_STMT and not not_stmt_boundary(v.op) {
                {
                    let (pl, ok) = pending_lines.get(vl)
                    if ok and pl == b.id as int32 {
                        pending_lines.remove(vl)
                        v.pos = v.pos.with_is_stmt()
                    }
                }
            }
            if i != j {
                b.values[j] = v
            }
            j += 1
        }
        {
            let (pl, ok) = pending_lines.get(b.pos)
            if ok and pl == b.id as int32 {
                b.pos = b.pos.with_is_stmt()
                pending_lines.remove(b.pos)
            }
        }
        b.truncate_values(j)
    }
}

//go:linkname is64_bit_float cmd/compile/internal/ssa.is64BitFloat
function is64_bit_float(mutable t: &types::Type) -> boolean {
    return t.size() == 8 and t.is_float()
}

//go:linkname is32_bit_float cmd/compile/internal/ssa.is32BitFloat
function is32_bit_float(mutable t: &types::Type) -> boolean {
    return t.size() == 4 and t.is_float()
}

//go:linkname is64_bit_int cmd/compile/internal/ssa.is64BitInt
function is64_bit_int(mutable t: &types::Type) -> boolean {
    return t.size() == 8 and t.is_integer()
}

//go:linkname is32_bit_int cmd/compile/internal/ssa.is32BitInt
function is32_bit_int(mutable t: &types::Type) -> boolean {
    return t.size() == 4 and t.is_integer()
}

//go:linkname is16_bit_int cmd/compile/internal/ssa.is16BitInt
function is16_bit_int(mutable t: &types::Type) -> boolean {
    return t.size() == 2 and t.is_integer()
}

//go:linkname is8_bit_int cmd/compile/internal/ssa.is8BitInt
function is8_bit_int(mutable t: &types::Type) -> boolean {
    return t.size() == 1 and t.is_integer()
}

//go:linkname is_ptr cmd/compile/internal/ssa.isPtr
function is_ptr(mutable t: &types::Type) -> boolean {
    return t.is_ptr_shaped()
}

//go:linkname copy_compatible_type cmd/compile/internal/ssa.copyCompatibleType
function copy_compatible_type(mutable t1: &types::Type, mutable t2: &types::Type) -> boolean {
    if t1.size() != t2.size() {
        return false
    }
    if t1.is_integer() {
        return t2.is_integer()
    }
    if is_ptr(t1) {
        return is_ptr(t2)
    }
    return t1.compare(t2) == types::CM_PEQ
}

//go:linkname merge_sym cmd/compile/internal/ssa.mergeSym
// merge_sym merges two symbolic offsets. There is no real merging of
// offsets, we just pick the non-nil one.
function merge_sym(x: Sym, y: Sym) -> Sym {
    if x == nil {
        return y
    }
    if y == nil {
        return x
    }
    panic(fmt::sprintf("mergeSym with two non-nil syms %v %v", x, y))
}

//go:linkname can_merge_sym cmd/compile/internal/ssa.canMergeSym
function can_merge_sym(x: Sym, y: Sym) -> boolean {
    return x == nil or y == nil
}

//go:linkname can_merge_load_clobber cmd/compile/internal/ssa.canMergeLoadClobber
// can_merge_load_clobber reports whether the load can be merged into target without
// invalidating the schedule.
// It also checks that the other non-load argument x is something we
// are ok with clobbering.
function can_merge_load_clobber(target: &Value, load: &Value, mutable x: &Value) -> boolean {
    when {
        x.uses == 2 and x.op == OP_PHI and x.args.length() == 2 and (x.args[0] == target or x.args[1] == target) and target.uses == 1 => {
        }
        x.uses > 1 => {
            return false
        }
    }
    let mutable loopnest = x.block.func.loopnest()
    if loopnest.depth(target.block.id) > loopnest.depth(x.block.id) {
        return false
    }
    return can_merge_load(target, load)
}

//go:linkname can_merge_load cmd/compile/internal/ssa.canMergeLoad
// can_merge_load reports whether the load can be merged into target without
// invalidating the schedule.
function can_merge_load(target: &Value, mutable load: &Value) -> boolean {
    if target.block.id != load.block.id {
        return false
    }
    if load.uses != 1 {
        return false
    }
    let mem = load.memory_arg()
    let mutable args: [&Value] = nil
    for a in target.args {
        if a != load and a.block.id == target.block.id {
            args = args.appending(a)
        }
    }
    let mutable mem_preds: {&Value: boolean} = nil
    {
        let mutable i = 0
        while args.length() > 0 {
            const LIMIT = 100
            if i >= LIMIT {
                return false
            }
            let mutable v = args[args.length() - 1]
            args = args[..<args.length() - 1]
            if target.block.id != v.block.id {
                i += 1
                continue
            }
            if v.op == OP_PHI {
                i += 1
                continue
            }
            if v.type.is_tuple() and v.type.field_type(1).is_memory() {
                return false
            }
            if v.op.sym_effect() & SYM_ADDR != 0 {
                return false
            }
            if v.type.is_memory() {
                if mem_preds == nil {
                    mem_preds = ({&Value: boolean})::new()
                    let mutable m = mem
                    const LIMIT = 50
                    {
                        let mutable i = 0
                        while i < LIMIT {
                            if m.op == OP_PHI {
                                break
                            }
                            if m.block.id != target.block.id {
                                break
                            }
                            if not m.type.is_memory() {
                                break
                            }
                            mem_preds[m] = true
                            if m.args.length() == 0 {
                                break
                            }
                            m = m.memory_arg()
                            i += 1
                        }
                    }
                }
                if mem_preds[v] {
                    i += 1
                    continue
                }
                return false
            }
            if v.args.length() > 0 and v.args[v.args.length() - 1] == mem {
                i += 1
                continue
            }
            for a in v.args {
                if target.block.id == a.block.id {
                    args = args.appending(a)
                }
            }
            i += 1
        }
    }
    return true
}

//go:linkname is_same_call cmd/compile/internal/ssa.isSameCall
// is_same_call reports whether aux is the same as the given named symbol.
function is_same_call(aux: Aux, name: string) -> boolean {
    let mutable fn = (assert_as<&AuxCall>(aux)).fn
    return fn != nil and fn.string() == name
}

//go:linkname is_malloc cmd/compile/internal/ssa.isMalloc
function is_malloc(aux: Aux) -> boolean {
    return is_new_object_inner(aux) or is_specialized_malloc(aux)
}

//go:linkname is_new_object_inner cmd/compile/internal/ssa.isNewObject
function is_new_object_inner(aux: Aux) -> boolean {
    let mutable fn = (assert_as<&AuxCall>(aux)).fn
    return fn != nil and fn.string() == "runtime.newobject"
}

//go:linkname is_specialized_malloc cmd/compile/internal/ssa.isSpecializedMalloc
function is_specialized_malloc(aux: Aux) -> boolean {
    let mutable fn = (assert_as<&AuxCall>(aux)).fn
    if fn == nil {
        return false
    }
    let name = fn.string()
    return strings::has_prefix(name, "runtime.mallocgcSmallNoScanSC") or strings::has_prefix(name, "runtime.mallocgcSmallScanNoHeaderSC") or strings::has_prefix(name, "runtime.mallocgcTinySC")
}

//go:linkname can_load_unaligned cmd/compile/internal/ssa.canLoadUnaligned
// can_load_unaligned reports if the architecture supports unaligned load operations.
function can_load_unaligned(c: &Config) -> boolean {
    return c.ctxt_field.arch.arch.alignment == 1
}

// nlzX returns the number of leading zeros.
function nlz64(x: int64) -> integer {
    return bits::leading_zeros64(x as uint64)
}

function nlz32(x: int32) -> integer {
    return bits::leading_zeros32(x as uint32)
}

function nlz16(x: int16) -> integer {
    return bits::leading_zeros16(x as uint16)
}

function nlz8(x: int8) -> integer {
    return bits::leading_zeros8(x as uint8)
}

// ntzX returns the number of trailing zeros.
function ntz64(x: int64) -> integer {
    return bits::trailing_zeros64(x as uint64)
}

function ntz32(x: int32) -> integer {
    return bits::trailing_zeros32(x as uint32)
}

function ntz16(x: int16) -> integer {
    return bits::trailing_zeros16(x as uint16)
}

function ntz8(x: int8) -> integer {
    return bits::trailing_zeros8(x as uint8)
}

// one_bit reports whether x contains exactly one set bit.
function one_bit<T: int8 | int16 | int32 | int64>(x: T) -> boolean {
    return x & (x - 1) == 0 and x != 0
}

// nto returns the number of trailing ones.
function nto(x: int64) -> int64 {
    return ntz64(~x) as int64
}

// logX returns logarithm of n base 2.
// n must be a positive power of 2 (isPowerOfTwoX returns true).
function log8(n: int8) -> int64 {
    return log8u(n as uint8)
}

function log16(n: int16) -> int64 {
    return log16u(n as uint16)
}

function log32(n: int32) -> int64 {
    return log32u(n as uint32)
}

function log64(n: int64) -> int64 {
    return log64u(n as uint64)
}

// logXu returns the logarithm of n base 2.
// n must be a power of 2 (isPowerOfTwo returns true)
function log8u(n: uint8) -> int64 {
    return (bits::len8(n) as int64) - 1
}

function log16u(n: uint16) -> int64 {
    return (bits::len16(n) as int64) - 1
}

function log32u(n: uint32) -> int64 {
    return (bits::len32(n) as int64) - 1
}

function log64u(n: uint64) -> int64 {
    return (bits::len64(n) as int64) - 1
}

// isPowerOfTwoX functions report whether n is a power of 2.
function is_power_of_two<T: int8 | int16 | int32 | int64 | uint8 | uint16 | uint32 | uint64>(n: T) -> boolean {
    return n > 0 and n & (n - 1) == 0
}

//go:linkname is32_bit cmd/compile/internal/ssa.is32Bit
// is32_bit reports whether n can be represented as a signed 32 bit integer.
function is32_bit(n: int64) -> boolean {
    return n == n as int32 as int64
}

//go:linkname is16_bit cmd/compile/internal/ssa.is16Bit
// is16_bit reports whether n can be represented as a signed 16 bit integer.
function is16_bit(n: int64) -> boolean {
    return n == n as int16 as int64
}

//go:linkname is8_bit cmd/compile/internal/ssa.is8Bit
// is8_bit reports whether n can be represented as a signed 8 bit integer.
function is8_bit(n: int64) -> boolean {
    return n == n as int8 as int64
}

//go:linkname is_u8_bit cmd/compile/internal/ssa.isU8Bit
// is_u8_bit reports whether n can be represented as an unsigned 8 bit integer.
function is_u8_bit(n: int64) -> boolean {
    return n == n as uint8 as int64
}

//go:linkname is12_bit cmd/compile/internal/ssa.is12Bit
// is12_bit reports whether n can be represented as a signed 12 bit integer.
function is12_bit(n: int64) -> boolean {
    return -(1 << 11) <= n and n < 1 << 11
}

//go:linkname is_u12_bit cmd/compile/internal/ssa.isU12Bit
// is_u12_bit reports whether n can be represented as an unsigned 12 bit integer.
function is_u12_bit(n: int64) -> boolean {
    return 0 <= n and n < 1 << 12
}

//go:linkname is_u16_bit cmd/compile/internal/ssa.isU16Bit
// is_u16_bit reports whether n can be represented as an unsigned 16 bit integer.
function is_u16_bit(n: int64) -> boolean {
    return n == n as uint16 as int64
}

//go:linkname is_u32_bit cmd/compile/internal/ssa.isU32Bit
// is_u32_bit reports whether n can be represented as an unsigned 32 bit integer.
function is_u32_bit(n: int64) -> boolean {
    return n == n as uint32 as int64
}

//go:linkname is20_bit cmd/compile/internal/ssa.is20Bit
// is20_bit reports whether n can be represented as a signed 20 bit integer.
function is20_bit(n: int64) -> boolean {
    return -(1 << 19) <= n and n < 1 << 19
}

// b2i translates a boolean value to 0 or 1 for assigning to auxInt.
function b2i(b: boolean) -> int64 {
    if b {
        return 1
    }
    return 0
}

// b2i32 translates a boolean value to 0 or 1.
function b2i32(b: boolean) -> int32 {
    if b {
        return 1
    }
    return 0
}

//go:linkname can_mul_strength_reduce cmd/compile/internal/ssa.canMulStrengthReduce
function can_mul_strength_reduce(config: &Config, x: int64) -> boolean {
    let (_, ok) = config.mul_recipes[x]
    return ok
}

//go:linkname can_mul_strength_reduce32 cmd/compile/internal/ssa.canMulStrengthReduce32
function can_mul_strength_reduce32(config: &Config, x: int32) -> boolean {
    let (_, ok) = config.mul_recipes[x as int64]
    return ok
}

//go:linkname mul_strength_reduce cmd/compile/internal/ssa.mulStrengthReduce
// mul_strength_reduce returns v*x evaluated at the location
// (block and source position) of m.
// canMulStrengthReduce must have returned true.
function mul_strength_reduce(m: &Value, v: &Value, x: int64) -> &Value {
    return v.block.func.config.mul_recipes[x].build(m, v)
}

//go:linkname mul_strength_reduce32 cmd/compile/internal/ssa.mulStrengthReduce32
// mul_strength_reduce32 returns v*x evaluated at the location
// (block and source position) of m.
// canMulStrengthReduce32 must have returned true.
// The upper 32 bits of m might be set to junk.
function mul_strength_reduce32(m: &Value, v: &Value, x: int32) -> &Value {
    return v.block.func.config.mul_recipes[x as int64].build(m, v)
}

//go:linkname shift_is_bounded cmd/compile/internal/ssa.shiftIsBounded
// shift_is_bounded reports whether (left/right) shift Value v is known to be bounded.
// A shift is bounded if it is shifting by less than the width of the shifted value.
function shift_is_bounded(v: &Value) -> boolean {
    return v.aux_int != 0
}

//go:linkname canon_less_than cmd/compile/internal/ssa.canonLessThan
// canon_less_than returns whether x is "ordered" less than y, for purposes of normalizing
// generated code as much as possible.
function canon_less_than(x: &Value, y: &Value) -> boolean {
    if x.op != y.op {
        return x.op < y.op
    }
    if not x.pos.same_file_and_line(y.pos) {
        return x.pos.before(y.pos)
    }
    return x.id < y.id
}

//go:linkname truncate64_fto32_f cmd/compile/internal/ssa.truncate64Fto32F
// truncate64_fto32_f converts a float64 value to a float32 preserving the bit pattern
// of the mantissa. It will panic if the truncation results in lost information.
function truncate64_fto32_f(f: float) -> float32 {
    if not is_exact_float32(f) {
        panic("truncate64Fto32F: truncation is not exact")
    }
    if not math::is_nan(f) {
        return f as float32
    }
    let b = math::float64bits(f)
    let m = b & ((1 << 52) - 1)
    let r = (((b >> 32) & (1 << 31)) | 0x7f800000 | (m >> (52 - 23))) as uint32
    return math::float32frombits(r)
}

//go:linkname division_needs_fix_up cmd/compile/internal/ssa.DivisionNeedsFixUp
// division_needs_fix_up reports whether the division needs fix-up code.
export function division_needs_fix_up(v: &Value) -> boolean {
    return v.aux_int == 0
}

//go:linkname aux_to32_f cmd/compile/internal/ssa.auxTo32F
// aux_to32_f decodes a float32 from the AuxInt value provided.
function aux_to32_f(i: int64) -> float32 {
    return truncate64_fto32_f(math::float64frombits(i as uint64))
}

//go:linkname aux_int_to_bool cmd/compile/internal/ssa.auxIntToBool
function aux_int_to_bool(i: int64) -> boolean {
    if i == 0 {
        return false
    }
    return true
}

//go:linkname aux_int_to_int8 cmd/compile/internal/ssa.auxIntToInt8
function aux_int_to_int8(i: int64) -> int8 {
    return i as int8
}

//go:linkname aux_int_to_int16 cmd/compile/internal/ssa.auxIntToInt16
function aux_int_to_int16(i: int64) -> int16 {
    return i as int16
}

//go:linkname aux_int_to_int32 cmd/compile/internal/ssa.auxIntToInt32
function aux_int_to_int32(i: int64) -> int32 {
    return i as int32
}

//go:linkname aux_int_to_int64 cmd/compile/internal/ssa.auxIntToInt64
function aux_int_to_int64(i: int64) -> int64 {
    return i
}

//go:linkname aux_int_to_uint8 cmd/compile/internal/ssa.auxIntToUint8
function aux_int_to_uint8(i: int64) -> uint8 {
    return i as uint8
}

//go:linkname aux_int_to_uint64 cmd/compile/internal/ssa.auxIntToUint64
function aux_int_to_uint64(i: int64) -> uint64 {
    return i as uint64
}

//go:linkname aux_int_to_float32 cmd/compile/internal/ssa.auxIntToFloat32
function aux_int_to_float32(i: int64) -> float32 {
    return math::float64frombits(i as uint64) as float32
}

//go:linkname aux_int_to_float64 cmd/compile/internal/ssa.auxIntToFloat64
function aux_int_to_float64(i: int64) -> float {
    return math::float64frombits(i as uint64)
}

//go:linkname aux_int_to_val_and_off cmd/compile/internal/ssa.auxIntToValAndOff
function aux_int_to_val_and_off(i: int64) -> ValAndOff {
    return i as ValAndOff
}

//go:linkname aux_int_to_arm64_bit_field cmd/compile/internal/ssa.auxIntToArm64BitField
function aux_int_to_arm64_bit_field(i: int64) -> Arm64BitField {
    return i as Arm64BitField
}

//go:linkname aux_int_to_arm64_conditional_params cmd/compile/internal/ssa.auxIntToArm64ConditionalParams
function aux_int_to_arm64_conditional_params(mutable i: int64) -> Arm64ConditionalParams {
    let mutable params = Arm64ConditionalParams {}
    params.cond_field = (i & 0xffff) as Op
    i >>= 16
    params.nzcv_field = (i & 0x0f) as uint8
    i >>= 4
    params.const_value_field = (i & 0x1f) as uint8
    i >>= 5
    params.ind = i == 1
    return params
}

//go:linkname aux_int_to_flag_constant cmd/compile/internal/ssa.auxIntToFlagConstant
function aux_int_to_flag_constant(x: int64) -> FlagConstant {
    return x as FlagConstant
}

//go:linkname aux_int_to_op cmd/compile/internal/ssa.auxIntToOp
function aux_int_to_op(cc: int64) -> Op {
    return cc as Op
}

//go:linkname bool_to_aux_int cmd/compile/internal/ssa.boolToAuxInt
function bool_to_aux_int(b: boolean) -> int64 {
    if b {
        return 1
    }
    return 0
}

//go:linkname int8_to_aux_int cmd/compile/internal/ssa.int8ToAuxInt
function int8_to_aux_int(i: int8) -> int64 {
    return i as int64
}

//go:linkname int16_to_aux_int cmd/compile/internal/ssa.int16ToAuxInt
function int16_to_aux_int(i: int16) -> int64 {
    return i as int64
}

//go:linkname int32_to_aux_int cmd/compile/internal/ssa.int32ToAuxInt
function int32_to_aux_int(i: int32) -> int64 {
    return i as int64
}

//go:linkname int64_to_aux_int cmd/compile/internal/ssa.int64ToAuxInt
function int64_to_aux_int(i: int64) -> int64 {
    return i
}

//go:linkname uint8_to_aux_int cmd/compile/internal/ssa.uint8ToAuxInt
function uint8_to_aux_int(i: uint8) -> int64 {
    return i as int8 as int64
}

//go:linkname uint64_to_aux_int cmd/compile/internal/ssa.uint64ToAuxInt
function uint64_to_aux_int(i: uint64) -> int64 {
    return i as int64
}

//go:linkname float32_to_aux_int cmd/compile/internal/ssa.float32ToAuxInt
function float32_to_aux_int(f: float32) -> int64 {
    return math::float64bits(f as float) as int64
}

//go:linkname float64_to_aux_int cmd/compile/internal/ssa.float64ToAuxInt
function float64_to_aux_int(f: float) -> int64 {
    return math::float64bits(f) as int64
}

//go:linkname val_and_off_to_aux_int cmd/compile/internal/ssa.valAndOffToAuxInt
function val_and_off_to_aux_int(v: ValAndOff) -> int64 {
    return v as int64
}

//go:linkname arm64_bit_field_to_aux_int cmd/compile/internal/ssa.arm64BitFieldToAuxInt
function arm64_bit_field_to_aux_int(v: Arm64BitField) -> int64 {
    return v as int64
}

//go:linkname arm64_conditional_params_to_aux_int cmd/compile/internal/ssa.arm64ConditionalParamsToAuxInt
function arm64_conditional_params_to_aux_int(v: Arm64ConditionalParams) -> int64 {
    if v.cond_field & ~0xffff != 0 {
        panic("condition value exceeds 16 bits")
    }
    let mutable i: int64 = 0
    if v.ind {
        i = 1 << 25
    }
    i |= (v.const_value_field as int64) << 20
    i |= (v.nzcv_field as int64) << 16
    i |= v.cond_field as int64
    return i
}

//go:linkname flag_constant_to_aux_int cmd/compile/internal/ssa.flagConstantToAuxInt
function flag_constant_to_aux_int(x: FlagConstant) -> int64 {
    return x as int64
}

//go:linkname op_to_aux_int cmd/compile/internal/ssa.opToAuxInt
function op_to_aux_int(o: Op) -> int64 {
    return o as int64
}

// Aux is an interface to hold miscellaneous data in Blocks and Values.
export interface Aux {
    function can_be_an_ssa_aux()
}

// for now only used to mark moves that need to avoid clobbering flags
type AuxMark = boolean

export function (AuxMark).can_be_an_ssa_aux() {
}

//go:linkname aux_mark cmd/compile/internal/ssa.AuxMark
export let mutable aux_mark: AuxMark

// StringAux wraps string values for use in Aux.
type StringAux = string

export function (StringAux).can_be_an_ssa_aux() {
}

//go:linkname aux_to_string cmd/compile/internal/ssa.auxToString
function aux_to_string(i: Aux) -> string {
    return assert_as<StringAux>(i) as string
}

type Int64Aux = int64

export function (Int64Aux).can_be_an_ssa_aux() {
}

//go:linkname int64_to_aux cmd/compile/internal/ssa.int64ToAux
function int64_to_aux(v: int64) -> Aux {
    return v as Int64Aux
}

//go:linkname aux_to_sym cmd/compile/internal/ssa.auxToSym
function aux_to_sym(i: Aux) -> Sym {
    let (s, _) = try_as<Sym>(i)
    return s
}

//go:linkname aux_to_type cmd/compile/internal/ssa.auxToType
function aux_to_type(i: Aux) -> &types::Type {
    return assert_as<&types::Type>(i)
}

//go:linkname aux_to_call cmd/compile/internal/ssa.auxToCall
function aux_to_call(i: Aux) -> &AuxCall {
    return assert_as<&AuxCall>(i)
}

//go:linkname aux_to_s390x_cc_mask cmd/compile/internal/ssa.auxToS390xCCMask
function aux_to_s390x_cc_mask(i: Aux) -> s390x::CCMask {
    return assert_as<s390x::CCMask>(i)
}

//go:linkname aux_to_s390x_rotate_params cmd/compile/internal/ssa.auxToS390xRotateParams
function aux_to_s390x_rotate_params(i: Aux) -> s390x::RotateParams {
    return assert_as<s390x::RotateParams>(i)
}

//go:linkname string_to_aux cmd/compile/internal/ssa.StringToAux
export function string_to_aux(s: string) -> Aux {
    return s as StringAux
}

//go:linkname sym_to_aux cmd/compile/internal/ssa.symToAux
function sym_to_aux(s: Sym) -> Aux {
    return s
}

//go:linkname call_to_aux cmd/compile/internal/ssa.callToAux
function call_to_aux(s: &AuxCall) -> Aux {
    return s
}

//go:linkname type_to_aux cmd/compile/internal/ssa.typeToAux
function type_to_aux(t: &types::Type) -> Aux {
    return t
}

//go:linkname s390x_cc_mask_to_aux cmd/compile/internal/ssa.s390xCCMaskToAux
function s390x_cc_mask_to_aux(c: s390x::CCMask) -> Aux {
    return c
}

//go:linkname s390x_rotate_params_to_aux cmd/compile/internal/ssa.s390xRotateParamsToAux
function s390x_rotate_params_to_aux(r: s390x::RotateParams) -> Aux {
    return r
}

//go:linkname uadd_ovf cmd/compile/internal/ssa.uaddOvf
// uadd_ovf reports whether unsigned a+b would overflow.
function uadd_ovf(a: int64, b: int64) -> boolean {
    return (a as uint64) + (b as uint64) < a as uint64
}

//go:linkname devirt_le_call cmd/compile/internal/ssa.devirtLECall
function devirt_le_call(mutable v: &Value, sym: &obj::LSym) -> &Value {
    v.op = OP_STATIC_LE_CALL
    let mutable auxcall = assert_as<&AuxCall>(v.aux)
    auxcall.fn = sym
    v.args[0].uses -= 1
    v.args[0..].copy_from(v.args[1..])
    v.args[v.args.length() - 1] = nil
    v.args = v.args[..<v.args.length() - 1]
    {
        let mutable f = v.block.func
        if f.pass.debug > 0 {
            f.warnl(v.pos, "de-virtualizing call")
        }
    }
    return v
}

//go:linkname is_same_ptr cmd/compile/internal/ssa.isSamePtr
// is_same_ptr reports whether p1 and p2 point to the same address.
function is_same_ptr(mutable p1: &Value, mutable p2: &Value) -> boolean {
    if p1 == p2 {
        return true
    }
    if p1.op != p2.op {
        while p1.op == OP_OFF_PTR and p1.aux_int == 0 {
            p1 = p1.args[0]
        }
        while p2.op == OP_OFF_PTR and p2.aux_int == 0 {
            p2 = p2.args[0]
        }
        if p1 == p2 {
            return true
        }
        if p1.op != p2.op {
            return false
        }
    }
    when p1.op is {
        OP_OFF_PTR => {
            return p1.aux_int == p2.aux_int and is_same_ptr(p1.args[0], p2.args[0])
        }
        OP_ADDR | OP_LOCAL_ADDR => {
            return p1.aux == p2.aux
        }
        OP_ADD_PTR => {
            return p1.args[1] == p2.args[1] and is_same_ptr(p1.args[0], p2.args[0])
        }
    }
    return false
}

//go:linkname is_stack_ptr cmd/compile/internal/ssa.isStackPtr
function is_stack_ptr(mutable v: &Value) -> boolean {
    while v.op == OP_OFF_PTR or v.op == OP_ADD_PTR {
        v = v.args[0]
    }
    return v.op == OP_SP or v.op == OP_LOCAL_ADDR
}

// disjoint reports whether the memory region specified by [p1:p1+n1)
// does not overlap with [p2:p2+n2).
// A return value of false does not imply the regions overlap.
function disjoint(mutable p1: &Value, n1: int64, mutable p2: &Value, n2: int64) -> boolean {
    if n1 == 0 or n2 == 0 {
        return true
    }
    if p1 == p2 {
        return false
    }
    let base_and_offset = function(ptr: &Value) -> (&Value, int64) {
        let mutable base: &Value = nil
        let mutable offset: int64 = 0
        (base, offset) = (ptr, 0)
        while base.op == OP_OFF_PTR {
            offset += base.aux_int
            base = base.args[0]
        }
        if opcode_table[base.op].nil_check {
            base = base.args[0]
        }
        return (base, offset)
    }
    if disjoint_types(p1.type, p2.type) {
        return true
    }
    let mutable off1: int64 = 0
    (p1, off1) = base_and_offset(p1)
    let mutable off2: int64 = 0
    (p2, off2) = base_and_offset(p2)
    if is_same_ptr(p1, p2) {
        return not overlap(off1, n1, off2, n2)
    }
    when p1.op is {
        OP_ADDR | OP_LOCAL_ADDR => {
            if p2.op == OP_ADDR or p2.op == OP_LOCAL_ADDR or p2.op == OP_SP {
                return true
            }
            return (p2.op == OP_ARG or p2.op == OP_ARG_INT_REG) and p1.args[0].op == OP_SP
        }
        OP_ARG | OP_ARG_INT_REG => {
            if p2.op == OP_SP or p2.op == OP_LOCAL_ADDR {
                return true
            }
        }
        OP_SP => {
            return p2.op == OP_ADDR or p2.op == OP_LOCAL_ADDR or p2.op == OP_ARG or p2.op == OP_ARG_INT_REG or p2.op == OP_SP
        }
    }
    return false
}

//go:linkname disjoint_types cmd/compile/internal/ssa.disjointTypes
// disjoint_types reports whether a memory region pointed to by a pointer of type
// t1 does not overlap with a memory region pointed to by a pointer of type t2 --
// based on type aliasing rules.
function disjoint_types(mutable t1: &types::Type, mutable t2: &types::Type) -> boolean {
    if t1.is_unsafe_ptr() or t2.is_unsafe_ptr() {
        return false
    }
    if not t1.is_ptr() or not t2.is_ptr() {
        return false
    }
    t1 = t1.elem()
    t2 = t2.elem()
    if t1.not_in_heap() or t2.not_in_heap() {
        return false
    }
    let is_ptr_shaped = function(mutable t: &types::Type) -> boolean {
        return t.size() as integer == types::ptr_size and t.has_pointers()
    }
    if (is_ptr_shaped(t1) and not t2.has_pointers()) or (is_ptr_shaped(t2) and not t1.has_pointers()) {
        return true
    }
    return false
}

//go:linkname move_size cmd/compile/internal/ssa.moveSize
// move_size returns the number of bytes an aligned MOV instruction moves.
function move_size(align: int64, c: &Config) -> int64 {
    when {
        align % 8 == 0 and c.ptr_size == 8 => {
            return 8
        }
        align % 4 == 0 => {
            return 4
        }
        align % 2 == 0 => {
            return 2
        }
    }
    return 1
}

//go:linkname merge_point cmd/compile/internal/ssa.mergePoint
// merge_point finds a block among a's blocks which dominates b and is itself
// dominated by all of a's blocks. Returns nil if it can't find one.
// Might return nil even if one does exist.
function merge_point(mutable b: &Block, a: [&Value]...) -> &Block {
    let mutable d = 100
    while d > 0 {
        for x in a {
            if b == x.block {
                jump 'found
            }
        }
        if b.preds.length() > 1 {
            return nil
        }
        b = b.preds[0].b
        d -= 1
    }
    return nil
    label 'found:
    let r = b
    let mutable na = 0
    while d > 0 {
        for x in a {
            if b == x.block {
                na += 1
            }
        }
        if na == a.length() {
            return r
        }
        if b.preds.length() > 1 {
            return nil
        }
        b = b.preds[0].b
        d -= 1
    }
    return nil
}

// clobber invalidates values. Returns true.
// clobber is used by rewrite rules to:
// A) make sure the values are really dead and never used again.
// B) decrement use counts of the values' args.
function clobber(vv: [&Value]...) -> boolean {
    for v in vv {
        v.reset(OP_INVALID)
    }
    return true
}

//go:linkname reset_copy cmd/compile/internal/ssa.resetCopy
// reset_copy resets v to be a copy of arg.
// Always returns true.
function reset_copy(mutable v: &Value, arg: &Value) -> boolean {
    v.reset(OP_COPY)
    v.add_arg(arg)
    return true
}

//go:linkname clobber_if_dead cmd/compile/internal/ssa.clobberIfDead
// clobber_if_dead resets v when use count is 1. Returns true.
// clobberIfDead is used by rewrite rules to decrement
// use counts of v's args when v is dead and never used.
function clobber_if_dead(mutable v: &Value) -> boolean {
    if v.uses == 1 {
        v.reset(OP_INVALID)
    }
    return true
}

//go:linkname note_rule cmd/compile/internal/ssa.noteRule
// note_rule is an easy way to track if a rule is matched when writing
// new ones.  Make the rule of interest also conditional on
// noteRule("note to self: rule of interest matched")
// and that message will print when the rule matches.
function note_rule(s: string) -> boolean {
    fmt::println(s)
    return true
}

//go:linkname count_rule cmd/compile/internal/ssa.countRule
// count_rule increments Func.ruleMatches[key].
// If Func.ruleMatches is non-nil at the end
// of compilation, it will be printed to stdout.
// This is intended to make it easier to find which functions
// which contain lots of rules matches when developing new rules.
function count_rule(v: &Value, key: string) -> boolean {
    let mutable f = v.block.func
    if f.rule_matches == nil {
        f.rule_matches = ({string: integer})::new()
    }
    f.rule_matches[key] += 1
    return true
}

//go:linkname warn_rule cmd/compile/internal/ssa.warnRule
// warn_rule generates compiler debug output with string s when
// v is not in autogenerated code, cond is true and the rule has fired.
function warn_rule(cond: boolean, mutable v: &Value, s: string) -> boolean {
    {
        let pos = v.pos
        if pos.line() > 1 and cond {
            v.block.func.warnl(pos, s)
        }
    }
    return true
}

//go:linkname flag_arg cmd/compile/internal/ssa.flagArg
// for a pseudo-op like (LessThan x), extract x.
function flag_arg(mutable v: &Value) -> &Value {
    if v.args.length() != 1 or not v.args[0].type.is_flags() {
        return nil
    }
    return v.args[0]
}

//go:linkname amd64_cap_avx_shift cmd/compile/internal/ssa.amd64CapAVXShift
// amd64_cap_avx_shift caps an AMD64 AVX vector shift amount c so that over-shifts
// always result in 0.
// These instructions have room for an 8-bit immediate and any value larger than
// the element width will result in 0 or -1 (for an arithmetic right shift).
// Thus, we simply cap this at 255.
function amd64_cap_avx_shift(aux_int: int64) -> uint8 {
    let u = aux_int_to_uint64(aux_int)
    if u > 255 {
        return 255
    }
    return u as uint8
}

//go:linkname arm64_negate cmd/compile/internal/ssa.arm64Negate
// arm64_negate finds the complement to an ARM64 condition code,
// for example !Equal -> NotEqual or !LessThan -> GreaterEqual
// For floating point, it's more subtle because NaN is unordered. We do
// !LessThanF -> NotLessThanF, the latter takes care of NaNs.
function arm64_negate(op: Op) -> Op {
    when op is {
        OP_ARM64_LESS_THAN => {
            return OP_ARM64_GREATER_EQUAL
        }
        OP_ARM64_LESS_THAN_U => {
            return OP_ARM64_GREATER_EQUAL_U
        }
        OP_ARM64_GREATER_THAN => {
            return OP_ARM64_LESS_EQUAL
        }
        OP_ARM64_GREATER_THAN_U => {
            return OP_ARM64_LESS_EQUAL_U
        }
        OP_ARM64_LESS_EQUAL => {
            return OP_ARM64_GREATER_THAN
        }
        OP_ARM64_LESS_EQUAL_U => {
            return OP_ARM64_GREATER_THAN_U
        }
        OP_ARM64_GREATER_EQUAL => {
            return OP_ARM64_LESS_THAN
        }
        OP_ARM64_GREATER_EQUAL_U => {
            return OP_ARM64_LESS_THAN_U
        }
        OP_ARM64_EQUAL => {
            return OP_ARM64_NOT_EQUAL
        }
        OP_ARM64_NOT_EQUAL => {
            return OP_ARM64_EQUAL
        }
        OP_ARM64_LESS_THAN_F => {
            return OP_ARM64_NOT_LESS_THAN_F
        }
        OP_ARM64_NOT_LESS_THAN_F => {
            return OP_ARM64_LESS_THAN_F
        }
        OP_ARM64_LESS_EQUAL_F => {
            return OP_ARM64_NOT_LESS_EQUAL_F
        }
        OP_ARM64_NOT_LESS_EQUAL_F => {
            return OP_ARM64_LESS_EQUAL_F
        }
        OP_ARM64_GREATER_THAN_F => {
            return OP_ARM64_NOT_GREATER_THAN_F
        }
        OP_ARM64_NOT_GREATER_THAN_F => {
            return OP_ARM64_GREATER_THAN_F
        }
        OP_ARM64_GREATER_EQUAL_F => {
            return OP_ARM64_NOT_GREATER_EQUAL_F
        }
        OP_ARM64_NOT_GREATER_EQUAL_F => {
            return OP_ARM64_GREATER_EQUAL_F
        }
        _ => {
            panic("unreachable")
        }
    }
}

//go:linkname arm64_invert cmd/compile/internal/ssa.arm64Invert
// arm64_invert evaluates (InvertFlags op), which
// is the same as altering the condition codes such
// that the same result would be produced if the arguments
// to the flag-generating instruction were reversed, e.g.
// (InvertFlags (CMP x y)) -> (CMP y x)
function arm64_invert(op: Op) -> Op {
    when op is {
        OP_ARM64_LESS_THAN => {
            return OP_ARM64_GREATER_THAN
        }
        OP_ARM64_LESS_THAN_U => {
            return OP_ARM64_GREATER_THAN_U
        }
        OP_ARM64_GREATER_THAN => {
            return OP_ARM64_LESS_THAN
        }
        OP_ARM64_GREATER_THAN_U => {
            return OP_ARM64_LESS_THAN_U
        }
        OP_ARM64_LESS_EQUAL => {
            return OP_ARM64_GREATER_EQUAL
        }
        OP_ARM64_LESS_EQUAL_U => {
            return OP_ARM64_GREATER_EQUAL_U
        }
        OP_ARM64_GREATER_EQUAL => {
            return OP_ARM64_LESS_EQUAL
        }
        OP_ARM64_GREATER_EQUAL_U => {
            return OP_ARM64_LESS_EQUAL_U
        }
        OP_ARM64_EQUAL | OP_ARM64_NOT_EQUAL => {
            return op
        }
        OP_ARM64_LESS_THAN_F => {
            return OP_ARM64_GREATER_THAN_F
        }
        OP_ARM64_GREATER_THAN_F => {
            return OP_ARM64_LESS_THAN_F
        }
        OP_ARM64_LESS_EQUAL_F => {
            return OP_ARM64_GREATER_EQUAL_F
        }
        OP_ARM64_GREATER_EQUAL_F => {
            return OP_ARM64_LESS_EQUAL_F
        }
        OP_ARM64_NOT_LESS_THAN_F => {
            return OP_ARM64_NOT_GREATER_THAN_F
        }
        OP_ARM64_NOT_GREATER_THAN_F => {
            return OP_ARM64_NOT_LESS_THAN_F
        }
        OP_ARM64_NOT_LESS_EQUAL_F => {
            return OP_ARM64_NOT_GREATER_EQUAL_F
        }
        OP_ARM64_NOT_GREATER_EQUAL_F => {
            return OP_ARM64_NOT_LESS_EQUAL_F
        }
        _ => {
            panic("unreachable")
        }
    }
}

//go:linkname cc_arm64_eval cmd/compile/internal/ssa.ccARM64Eval
// evaluate an ARM64 op against a flags value
// that is potentially constant; return 1 for true,
// -1 for false, and 0 for not constant.
function cc_arm64_eval(op: Op, flags: &Value) -> integer {
    let fop = flags.op
    if fop == OP_ARM64_INVERT_FLAGS {
        return -cc_arm64_eval(op, flags.args[0])
    }
    if fop != OP_ARM64_FLAG_CONSTANT {
        return 0
    }
    let fc = flags.aux_int as FlagConstant
    let b2i = function(b: boolean) -> integer {
        if b {
            return 1
        }
        return -1
    }
    when op is {
        OP_ARM64_EQUAL => {
            return b2i(fc.eq())
        }
        OP_ARM64_NOT_EQUAL => {
            return b2i(fc.ne())
        }
        OP_ARM64_LESS_THAN => {
            return b2i(fc.lt())
        }
        OP_ARM64_LESS_THAN_U => {
            return b2i(fc.ult())
        }
        OP_ARM64_GREATER_THAN => {
            return b2i(fc.gt())
        }
        OP_ARM64_GREATER_THAN_U => {
            return b2i(fc.ugt())
        }
        OP_ARM64_LESS_EQUAL => {
            return b2i(fc.le())
        }
        OP_ARM64_LESS_EQUAL_U => {
            return b2i(fc.ule())
        }
        OP_ARM64_GREATER_EQUAL => {
            return b2i(fc.ge())
        }
        OP_ARM64_GREATER_EQUAL_U => {
            return b2i(fc.uge())
        }
    }
    return 0
}

//go:linkname log_rule cmd/compile/internal/ssa.logRule
// log_rule logs the use of the rule s. This will only be enabled if
// rewrite rules were generated with the -log option, see _gen/rulegen.go.
function log_rule(s: string) {
    if rule_file == nil {
        let (w, err) = os::open_file(filepath::join(os::getenv("GOROOT"), "src", "rulelog"), os::O_CREATE | os::O_WRONLY | os::O_APPEND, 0o666)
        if err != nil {
            panic(err)
        }
        rule_file = w
    }
    fmt::fprintln(rule_file, s)
}

//go:linkname rule_file cmd/compile/internal/ssa.ruleFile
let mutable rule_file: io::Writer

//go:linkname is_const_zero cmd/compile/internal/ssa.isConstZero
function is_const_zero(v: &Value) -> boolean {
    when v.op is {
        OP_CONST_NIL => {
            return true
        }
        OP_CONST64 | OP_CONST32 | OP_CONST16 | OP_CONST8 | OP_CONST_BOOL | OP_CONST32_F | OP_CONST64_F => {
            return v.aux_int == 0
        }
        OP_STRING_MAKE | OP_I_MAKE | OP_COMPLEX_MAKE => {
            return is_const_zero(v.args[0]) and is_const_zero(v.args[1])
        }
        OP_SLICE_MAKE => {
            return is_const_zero(v.args[0]) and is_const_zero(v.args[1]) and is_const_zero(v.args[2])
        }
        OP_STRING_PTR | OP_STRING_LEN | OP_SLICE_PTR | OP_SLICE_LEN | OP_SLICE_CAP | OP_I_TAB | OP_I_DATA | OP_COMPLEX_REAL | OP_COMPLEX_IMAG => {
            return is_const_zero(v.args[0])
        }
    }
    return false
}

//go:linkname reciprocal_exact64 cmd/compile/internal/ssa.reciprocalExact64
// reciprocal_exact64 reports whether 1/c is exactly representable.
function reciprocal_exact64(c: float) -> boolean {
    let b = math::float64bits(c)
    let man = b & ((1 << 52) - 1)
    if man != 0 {
        return false
    }
    let exp = (b >> 52) & ((1 << 11) - 1)
    when exp is {
        0 => {
            return false
        }
        0x7ff => {
            return false
        }
        0x7fe => {
            return false
        }
        _ => {
            return true
        }
    }
}

//go:linkname reciprocal_exact32 cmd/compile/internal/ssa.reciprocalExact32
// reciprocal_exact32 reports whether 1/c is exactly representable.
function reciprocal_exact32(c: float32) -> boolean {
    let b = math::float32bits(c)
    let man = b & ((1 << 23) - 1)
    if man != 0 {
        return false
    }
    let exp = (b >> 23) & ((1 << 8) - 1)
    when exp is {
        0 => {
            return false
        }
        0xff => {
            return false
        }
        0xfe => {
            return false
        }
        _ => {
            return true
        }
    }
}

//go:linkname is_arm_imm_rot cmd/compile/internal/ssa.isARMImmRot
// check if an immediate can be directly encoded into an ARM's instruction.
function is_arm_imm_rot(mutable v: uint32) -> boolean {
    {
        let mutable i = 0
        while i < 16 {
            if v & ~(0xff as uint32) == 0 {
                return true
            }
            v = (v << 2) | (v >> 30)
            i += 1
        }
    }
    return false
}

// overlap reports whether the ranges given by the given offset and
// size pairs overlap.
function overlap(offset1: int64, size1: int64, offset2: int64, size2: int64) -> boolean {
    if offset1 >= offset2 and offset2 + size2 > offset1 {
        return true
    }
    if offset2 >= offset1 and offset1 + size1 > offset2 {
        return true
    }
    return false
}

//go:linkname zero_upper32_bits cmd/compile/internal/ssa.ZeroUpper32Bits
// check if value zeroes out upper 32-bit of 64-bit register.
// depth limits recursion depth. In AMD64.rules 3 is used as limit,
// because it catches same amount of cases as 4.
export function zero_upper32_bits(mutable x: &Value, depth: integer) -> boolean {
    if x.type.is_signed() and x.type.size() < 8 {
        return false
    }
    when x.op is {
        OP_AMD64_MOV_LCONST | OP_AMD64_MOV_LLOAD | OP_AMD64_MOVLQZX | OP_AMD64_MOV_LLOADIDX1 | OP_AMD64_MOV_WLOAD | OP_AMD64_MOV_WLOADIDX1 | OP_AMD64_MOV_BLOAD | OP_AMD64_MOV_BLOADIDX1 | OP_AMD64_MOV_LLOADIDX4 | OP_AMD64_ADD_LLOAD | OP_AMD64_SUB_LLOAD | OP_AMD64_AND_LLOAD | OP_AMD64_OR_LLOAD | OP_AMD64_XOR_LLOAD | OP_AMD64_CVTTSD2_SL | OP_AMD64_ADDL | OP_AMD64_ADD_LCONST | OP_AMD64_SUBL | OP_AMD64_SUB_LCONST | OP_AMD64_ANDL | OP_AMD64_AND_LCONST | OP_AMD64_ORL | OP_AMD64_OR_LCONST | OP_AMD64_XORL | OP_AMD64_XOR_LCONST | OP_AMD64_NEGL | OP_AMD64_NOTL | OP_AMD64_SHRL | OP_AMD64_SHR_LCONST | OP_AMD64_SARL | OP_AMD64_SAR_LCONST | OP_AMD64_SHLL | OP_AMD64_SHL_LCONST => {
            return true
        }
        OP_AMD64_MOV_QCONST => {
            return x.aux_int as uint32 as uint64 == x.aux_int as uint64
        }
        OP_ARM64_REV16_W | OP_ARM64_REVW | OP_ARM64_RBITW | OP_ARM64_CLZW | OP_ARM64_EXTR_WCONST | OP_ARM64_MULW | OP_ARM64_MNEGW | OP_ARM64_UDIVW | OP_ARM64_DIVW | OP_ARM64_UMODW | OP_ARM64_MADDW | OP_ARM64_MSUBW | OP_ARM64_RORW | OP_ARM64_ROR_WCONST => {
            return true
        }
        OP_ARG => {
            return x.type.size() == 4 and x.block.func.config.arch == "amd64"
        }
        OP_PHI | OP_SELECT0 | OP_SELECT1 => {
            if depth <= 0 {
                return false
            }
            for i in 0..<x.args.length() {
                if not zero_upper32_bits(x.args[i], depth - 1) {
                    return false
                }
            }
            return true
        }
    }
    return false
}

//go:linkname zero_upper48_bits cmd/compile/internal/ssa.ZeroUpper48Bits
// zero_upper48_bits is similar to ZeroUpper32Bits, but for upper 48 bits.
export function zero_upper48_bits(mutable x: &Value, depth: integer) -> boolean {
    if x.type.is_signed() and x.type.size() < 8 {
        return false
    }
    when x.op is {
        OP_AMD64_MOVWQZX | OP_AMD64_MOV_WLOAD | OP_AMD64_MOV_WLOADIDX1 | OP_AMD64_MOV_WLOADIDX2 => {
            return true
        }
        OP_AMD64_MOV_QCONST | OP_AMD64_MOV_LCONST => {
            return x.aux_int as uint16 as uint64 == x.aux_int as uint64
        }
        OP_ARG => {
            return x.type.size() == 2 and x.block.func.config.arch == "amd64"
        }
        OP_PHI | OP_SELECT0 | OP_SELECT1 => {
            if depth <= 0 {
                return false
            }
            for i in 0..<x.args.length() {
                if not zero_upper48_bits(x.args[i], depth - 1) {
                    return false
                }
            }
            return true
        }
    }
    return false
}

//go:linkname zero_upper56_bits cmd/compile/internal/ssa.ZeroUpper56Bits
// zero_upper56_bits is similar to ZeroUpper32Bits, but for upper 56 bits.
export function zero_upper56_bits(mutable x: &Value, depth: integer) -> boolean {
    if x.type.is_signed() and x.type.size() < 8 {
        return false
    }
    when x.op is {
        OP_AMD64_MOVBQZX | OP_AMD64_MOV_BLOAD | OP_AMD64_MOV_BLOADIDX1 => {
            return true
        }
        OP_AMD64_MOV_QCONST | OP_AMD64_MOV_LCONST => {
            return x.aux_int as uint8 as uint64 == x.aux_int as uint64
        }
        OP_ARG => {
            return x.type.size() == 1 and x.block.func.config.arch == "amd64"
        }
        OP_PHI | OP_SELECT0 | OP_SELECT1 => {
            if depth <= 0 {
                return false
            }
            for i in 0..<x.args.length() {
                if not zero_upper56_bits(x.args[i], depth - 1) {
                    return false
                }
            }
            return true
        }
    }
    return false
}

//go:linkname is_inlinable_memclr cmd/compile/internal/ssa.isInlinableMemclr
function is_inlinable_memclr(c: &Config, sz: int64) -> boolean {
    if sz < 0 {
        return false
    }
    when c.arch is {
        "amd64" | "arm64" => {
            return true
        }
        "ppc64le" | "ppc64" | "loong64" => {
            return sz < 512
        }
    }
    return false
}

//go:linkname is_inlinable_memmove_inner cmd/compile/internal/ssa.isInlinableMemmove
// is_inlinable_memmove_inner reports whether the given arch performs a Move of the given size
// faster than memmove. It will only return true if replacing the memmove with a Move is
// safe, either because Move will do all of its loads before any of its stores, or
// because the arguments are known to be disjoint.
// This is used as a check for replacing memmove with Move ops.
function is_inlinable_memmove_inner(dst: &Value, src: &Value, sz: int64, c: &Config) -> boolean {
    when c.arch is {
        "amd64" => {
            return sz <= 16 or (sz < 1024 and disjoint(dst, sz, src, sz))
        }
        "arm64" => {
            return sz <= 64 or (sz <= 1024 and disjoint(dst, sz, src, sz))
        }
        "loong64" => {
            return sz <= 16 or (sz <= 64 and disjoint(dst, sz, src, sz))
        }
        "386" => {
            return sz <= 8
        }
        "s390x" | "ppc64" | "ppc64le" => {
            return sz <= 8 or disjoint(dst, sz, src, sz)
        }
        "arm" | "mips" | "mips64" | "mipsle" | "mips64le" => {
            return sz <= 4
        }
    }
    return false
}

//go:linkname is_inlinable_memmove cmd/compile/internal/ssa.IsInlinableMemmove
export function is_inlinable_memmove(dst: &Value, src: &Value, sz: int64, c: &Config) -> boolean {
    return is_inlinable_memmove_inner(dst, src, sz, c)
}

//go:linkname log_large_copy_inner cmd/compile/internal/ssa.logLargeCopy
// log_large_copy_inner logs the occurrence of a large copy.
// The best place to do this is in the rewrite rules where the size of the move is easy to find.
// "Large" is arbitrarily chosen to be 128 bytes; this may change.
function log_large_copy_inner(v: &Value, s: int64) -> boolean {
    if s < 128 {
        return true
    }
    if logopt::enabled() {
        logopt::log_opt(v.pos, "copy", "lower", v.block.func.name, fmt::sprintf("%d bytes", s))
    }
    return true
}

//go:linkname log_large_copy cmd/compile/internal/ssa.LogLargeCopy
export function log_large_copy(func_name: string, pos: src::XPos, s: int64) {
    if s < 128 {
        return
    }
    if logopt::enabled() {
        logopt::log_opt(pos, "copy", "lower", func_name, fmt::sprintf("%d bytes", s))
    }
}

//go:linkname has_small_rotate cmd/compile/internal/ssa.hasSmallRotate
// has_small_rotate reports whether the architecture has rotate instructions
// for sizes < 32-bit.  This is used to decide whether to promote some rotations.
function has_small_rotate(c: &Config) -> boolean {
    when c.arch is {
        "amd64" | "386" => {
            return true
        }
        _ => {
            return false
        }
    }
}

//go:linkname supports_ppc64_pc_rel cmd/compile/internal/ssa.supportsPPC64PCRel
function supports_ppc64_pc_rel() -> boolean {
    return buildcfg::goppc64 >= 10 and buildcfg::goos == "linux"
}

//go:linkname new_ppc64_shift_aux_int cmd/compile/internal/ssa.newPPC64ShiftAuxInt
function new_ppc64_shift_aux_int(sh: int64, mb: int64, me: int64, sz: int64) -> int32 {
    if sh < 0 or sh >= sz {
        panic("PPC64 shift arg sh out of range")
    }
    if mb < 0 or mb >= sz {
        panic("PPC64 shift arg mb out of range")
    }
    if me < 0 or me >= sz {
        panic("PPC64 shift arg me out of range")
    }
    return ((sh << 16) | (mb << 8) | me) as int32
}

//go:linkname get_ppc64_shiftsh cmd/compile/internal/ssa.GetPPC64Shiftsh
export function get_ppc64_shiftsh(auxint: int64) -> int64 {
    return (auxint >> 16) as int8 as int64
}

//go:linkname get_ppc64_shiftmb cmd/compile/internal/ssa.GetPPC64Shiftmb
export function get_ppc64_shiftmb(auxint: int64) -> int64 {
    return (auxint >> 8) as int8 as int64
}

//go:linkname is_ppc64_word_rotate_mask cmd/compile/internal/ssa.isPPC64WordRotateMask
// Test if this value can encoded as a mask for a rlwinm like
// operation.  Masks can also extend from the msb and wrap to
// the lsb too.  That is, the valid masks are 32 bit strings
// of the form: 0..01..10..0 or 1..10..01..1 or 1...1
// Note: This ignores the upper 32 bits of the input. When a
// zero extended result is desired (e.g a 64 bit result), the
// user must verify the upper 32 bits are 0 and the mask is
// contiguous (that is, non-wrapping).
function is_ppc64_word_rotate_mask(v64: int64) -> boolean {
    let v = v64 as uint32
    let vp = (v & -v) + v
    let vn = ~v
    let vpn = (vn & -vn) + vn
    return (v & vp == 0 or vn & vpn == 0) and v != 0
}

//go:linkname is_ppc64_word_rotate_mask_non_wrapping cmd/compile/internal/ssa.isPPC64WordRotateMaskNonWrapping
// Test if this mask is a valid, contiguous bitmask which can be
// represented by a RLWNM mask and also clears the upper 32 bits
// of the register.
function is_ppc64_word_rotate_mask_non_wrapping(v64: int64) -> boolean {
    let v = v64 as uint32
    let vp = (v & -v) + v
    return v & vp == 0 and v != 0 and v64 as uint32 as uint64 == v64 as uint64
}

//go:linkname encode_ppc64_rotate_mask cmd/compile/internal/ssa.encodePPC64RotateMask
// Compress mask and shift into single value of the form
// me | mb<<8 | rotate<<16 | nbits<<24 where me and mb can
// be used to regenerate the input mask.
function encode_ppc64_rotate_mask(rotate: int64, mask: int64, nbits: int64) -> int64 {
    let mutable mb: integer = 0
    let mutable me: integer = 0
    let mutable mbn: integer = 0
    let mutable men: integer = 0
    if mask == 0 or ~mask == 0 or rotate >= nbits {
        panic(fmt::sprintf("invalid PPC64 rotate mask: %x %d %d", mask as uint64, rotate, nbits))
    } else if nbits == 32 {
        mb = bits::leading_zeros32(mask as uint32)
        me = 32 - bits::trailing_zeros32(mask as uint32)
        mbn = bits::leading_zeros32(~(mask as uint32))
        men = 32 - bits::trailing_zeros32(~(mask as uint32))
    } else {
        mb = bits::leading_zeros64(mask as uint64)
        me = 64 - bits::trailing_zeros64(mask as uint64)
        mbn = bits::leading_zeros64(~(mask as uint64))
        men = 64 - bits::trailing_zeros64(~(mask as uint64))
    }
    if mb == 0 and me == nbits as integer {
        (mb, me) = (men, mbn)
    }
    return (me as int64) | ((mb << 8) as int64) | (rotate << 16) | (nbits << 24)
}

//go:linkname merge_ppc64_rldic_land_sr_dconst cmd/compile/internal/ssa.mergePPC64RLDICLandSRDconst
// Merge (RLDICL [encoded] (SRDconst [s] x)) into (RLDICL [new_encoded] x)
// SRDconst on PPC64 is an extended mnemonic of RLDICL. If the input to an
// RLDICL is an SRDconst, and the RLDICL does not rotate its value, the two
// operations can be combined. This functions assumes the two opcodes can
// be merged, and returns an encoded rotate+mask value of the combined RLDICL.
function merge_ppc64_rldic_land_sr_dconst(mutable encoded: int64, s: int64) -> int64 {
    let mb = s
    let r = 64 - s
    if (encoded >> 8) & 0xFF < mb {
        encoded = (encoded & ~0xFF00) | (mb << 8)
    }
    if encoded & 0xFF0000 != 0 {
        panic("non-zero rotate")
    }
    return encoded | (r << 16)
}

//go:linkname decode_ppc64_rotate_mask cmd/compile/internal/ssa.DecodePPC64RotateMask
// decode_ppc64_rotate_mask is the inverse operation of encodePPC64RotateMask.  The values returned as
// mb and me satisfy the POWER ISA definition of MASK(x,y) where MASK(mb,me) = mask.
export function decode_ppc64_rotate_mask(sauxint: int64) -> (int64, int64, int64, uint64) {
    let mutable rotate: int64 = 0
    let mutable mb: int64 = 0
    let mutable me: int64 = 0
    let mutable mask: uint64 = 0
    let auxint = sauxint as uint64
    rotate = ((auxint >> 16) & 0xFF) as int64
    mb = ((auxint >> 8) & 0xFF) as int64
    me = ((auxint >> 0) & 0xFF) as int64
    let nbits = ((auxint >> 24) & 0xFF) as int64
    mask = ((1 << ((nbits - mb) as uint)) - 1) ^ ((1 << ((nbits - me) as uint)) - 1)
    if mb > me {
        mask = ~mask
    }
    if nbits == 32 {
        mask = mask as uint32 as uint64
    }
    me = (me - 1) & (nbits - 1)
    return (rotate, mb, me, mask)
}

//go:linkname is_ppc64_valid_shift_mask cmd/compile/internal/ssa.isPPC64ValidShiftMask
// This verifies that the mask is a set of
// consecutive bits including the least
// significant bit.
function is_ppc64_valid_shift_mask(v: int64) -> boolean {
    if v != 0 and (v + 1) & v == 0 {
        return true
    }
    return false
}

//go:linkname get_ppc64_shift_mask_length cmd/compile/internal/ssa.getPPC64ShiftMaskLength
function get_ppc64_shift_mask_length(v: int64) -> int64 {
    return bits::len64(v as uint64) as int64
}

//go:linkname merge_ppc64_r_shift_mask cmd/compile/internal/ssa.mergePPC64RShiftMask
// Decompose a shift right into an equivalent rotate/mask,
// and return mask & m.
function merge_ppc64_r_shift_mask(m: int64, s: int64, nbits: int64) -> int64 {
    let smask = (((1 << (nbits as uint)) - 1) as uint64) >> (s as uint)
    return m & (smask as int64)
}

//go:linkname merge_ppc64_and_srwi cmd/compile/internal/ssa.mergePPC64AndSrwi
// Combine (ANDconst [m] (SRWconst [s])) into (RLWINM [y]) or return 0
function merge_ppc64_and_srwi(m: int64, s: int64) -> int64 {
    let mask = merge_ppc64_r_shift_mask(m, s, 32)
    if not is_ppc64_word_rotate_mask(mask) {
        return 0
    }
    return encode_ppc64_rotate_mask((32 - s) & 31, mask, 32)
}

//go:linkname merge_ppc64_and_srdi cmd/compile/internal/ssa.mergePPC64AndSrdi
// Combine (ANDconst [m] (SRDconst [s])) into (RLWINM [y]) or return 0
function merge_ppc64_and_srdi(m: int64, s: int64) -> int64 {
    let mask = merge_ppc64_r_shift_mask(m, s, 64)
    let rv = bits::rotate_left64(0xFFFFFFFF00000000, -(s as integer))
    if rv & (mask as uint64) != 0 {
        return 0
    }
    if not is_ppc64_word_rotate_mask_non_wrapping(mask) {
        return 0
    }
    return encode_ppc64_rotate_mask((32 - s) & 31, mask, 32)
}

//go:linkname merge_ppc64_and_sldi cmd/compile/internal/ssa.mergePPC64AndSldi
// Combine (ANDconst [m] (SLDconst [s])) into (RLWINM [y]) or return 0
function merge_ppc64_and_sldi(m: int64, s: int64) -> int64 {
    let mask = (-1 << s) & m
    let rv = bits::rotate_left64(0xFFFFFFFF00000000, s as integer)
    if rv & (mask as uint64) != 0 {
        return 0
    }
    if not is_ppc64_word_rotate_mask_non_wrapping(mask) {
        return 0
    }
    return encode_ppc64_rotate_mask(s & 31, mask, 32)
}

//go:linkname merge_ppc64_clrlsldi_srw cmd/compile/internal/ssa.mergePPC64ClrlsldiSrw
// Test if a word shift right feeding into a CLRLSLDI can be merged into RLWINM.
// Return the encoded RLWINM constant, or 0 if they cannot be merged.
function merge_ppc64_clrlsldi_srw(sld: int64, srw: int64) -> int64 {
    let mask_1 = (0xFFFFFFFF >> (srw as uint)) as uint64
    let mask_2 = (0xFFFFFFFFFFFFFFFF as uint64) >> (get_ppc64_shiftmb(sld) as uint)
    let mask_3 = (mask_1 & mask_2) << (get_ppc64_shiftsh(sld) as uint)
    let r_1 = 32 - srw
    let r_2 = get_ppc64_shiftsh(sld)
    let r_3 = (r_1 + r_2) & 31
    if mask_3 as uint32 as uint64 != mask_3 or mask_3 == 0 {
        return 0
    }
    return encode_ppc64_rotate_mask(r_3, mask_3 as int64, 32)
}

//go:linkname merge_ppc64_clrlsldi_srd cmd/compile/internal/ssa.mergePPC64ClrlsldiSrd
// Test if a doubleword shift right feeding into a CLRLSLDI can be merged into RLWINM.
// Return the encoded RLWINM constant, or 0 if they cannot be merged.
function merge_ppc64_clrlsldi_srd(sld: int64, srd: int64) -> int64 {
    let mask_1 = (0xFFFFFFFFFFFFFFFF as uint64) >> (srd as uint)
    let mask_2 = (0xFFFFFFFFFFFFFFFF as uint64) >> (get_ppc64_shiftmb(sld) as uint)
    let mask_3 = (mask_1 & mask_2) << (get_ppc64_shiftsh(sld) as uint)
    let r_1 = 64 - srd
    let r_2 = get_ppc64_shiftsh(sld)
    let r_3 = (r_1 + r_2) & 63
    if mask_3 as uint32 as uint64 != mask_3 or mask_3 == 0 {
        return 0
    }
    let v1 = bits::rotate_left64(0xFFFFFFFF00000000, r_3 as integer)
    if v1 & mask_3 != 0 {
        return 0
    }
    return encode_ppc64_rotate_mask(r_3 & 31, mask_3 as int64, 32)
}

//go:linkname merge_ppc64_clrlsldi_rlwinm cmd/compile/internal/ssa.mergePPC64ClrlsldiRlwinm
// Test if a RLWINM feeding into a CLRLSLDI can be merged into RLWINM.  Return
// the encoded RLWINM constant, or 0 if they cannot be merged.
function merge_ppc64_clrlsldi_rlwinm(sld: int32, rlw: int64) -> int64 {
    let (r_1, _, _, mask_1) = decode_ppc64_rotate_mask(rlw)
    let mask_2 = (0xFFFFFFFFFFFFFFFF as uint64) >> (get_ppc64_shiftmb(sld as int64) as uint)
    let mask_3 = (mask_1 & mask_2) << (get_ppc64_shiftsh(sld as int64) as uint)
    let r_2 = get_ppc64_shiftsh(sld as int64)
    let r_3 = (r_1 + r_2) & 31
    if not is_ppc64_word_rotate_mask(mask_3 as int64) or mask_3 as uint32 as uint64 != mask_3 {
        return 0
    }
    return encode_ppc64_rotate_mask(r_3, mask_3 as int64, 32)
}

//go:linkname merge_ppc64_and_rlwinm cmd/compile/internal/ssa.mergePPC64AndRlwinm
// Test if RLWINM feeding into an ANDconst can be merged. Return the encoded RLWINM constant,
// or 0 if they cannot be merged.
function merge_ppc64_and_rlwinm(mask: uint32, rlw: int64) -> int64 {
    let (r, _, _, mask_rlw) = decode_ppc64_rotate_mask(rlw)
    let mask_out = mask_rlw & (mask as uint64)
    if not is_ppc64_word_rotate_mask(mask_out as int64) {
        return 0
    }
    return encode_ppc64_rotate_mask(r, mask_out as int64, 32)
}

//go:linkname merge_ppc64_movwzreg_rlwinm cmd/compile/internal/ssa.mergePPC64MovwzregRlwinm
// Test if RLWINM opcode rlw clears the upper 32 bits of the
// result. Return rlw if it does, 0 otherwise.
function merge_ppc64_movwzreg_rlwinm(rlw: int64) -> int64 {
    let (_, mb, me, _) = decode_ppc64_rotate_mask(rlw)
    if mb > me {
        return 0
    }
    return rlw
}

//go:linkname merge_ppc64_rlwinm_and cmd/compile/internal/ssa.mergePPC64RlwinmAnd
// Test if AND feeding into an ANDconst can be merged. Return the encoded RLWINM constant,
// or 0 if they cannot be merged.
function merge_ppc64_rlwinm_and(rlw: int64, mask: uint32) -> int64 {
    let (r, _, _, mask_rlw) = decode_ppc64_rotate_mask(rlw)
    let r_mask = bits::rotate_left32(mask, r as integer)
    let mask_out = mask_rlw & (r_mask as uint64)
    if not is_ppc64_word_rotate_mask(mask_out as int64) {
        return 0
    }
    return encode_ppc64_rotate_mask(r, mask_out as int64, 32)
}

//go:linkname merge_ppc64_sldi_rlwinm cmd/compile/internal/ssa.mergePPC64SldiRlwinm
// Test if RLWINM feeding into SRDconst can be merged. Return the encoded RLIWNM constant,
// or 0 if they cannot be merged.
function merge_ppc64_sldi_rlwinm(sldi: int64, rlw: int64) -> int64 {
    let (r_1, mb, me, mask_1) = decode_ppc64_rotate_mask(rlw)
    if mb > me or mb < sldi {
        return 0
    }
    let mask_3 = mask_1 << sldi
    let r_3 = (r_1 + sldi) & 31
    if mask_3 as uint32 as uint64 != mask_3 {
        return 0
    }
    return encode_ppc64_rotate_mask(r_3, mask_3 as int64, 32)
}

//go:linkname merge_ppc64_sldi_srw cmd/compile/internal/ssa.mergePPC64SldiSrw
// Compute the encoded RLWINM constant from combining (SLDconst [sld] (SRWconst [srw] x)),
// or return 0 if they cannot be combined.
function merge_ppc64_sldi_srw(sld: int64, srw: int64) -> int64 {
    if sld > srw or srw >= 32 {
        return 0
    }
    let mask_r = (0xFFFFFFFF as uint32) >> (srw as uint)
    let mask_l = (0xFFFFFFFF as uint32) >> (sld as uint)
    let mask = (mask_r & mask_l) << (sld as uint)
    return encode_ppc64_rotate_mask((32 - srw + sld) & 31, mask as int64, 32)
}

//go:linkname convert_ppc64_op_to_op_cc cmd/compile/internal/ssa.convertPPC64OpToOpCC
// Convert a PPC64 opcode from the Op to OpCC form. This converts (op x y)
// to (Select0 (opCC x y)) without having to explicitly fixup every user
// of op.
// E.g consider the case:
// a = (ADD x y)
// b = (CMPconst [0] a)
// c = (OR a z)
// A rule like (CMPconst [0] (ADD x y)) => (CMPconst [0] (Select0 (ADDCC x y)))
// would produce:
// a  = (ADD x y)
// a' = (ADDCC x y)
// a” = (Select0 a')
// b  = (CMPconst [0] a”)
// c  = (OR a z)
// which makes it impossible to rewrite the second user. Instead the result
// of this conversion is:
// a' = (ADDCC x y)
// a  = (Select0 a')
// b  = (CMPconst [0] a)
// c  = (OR a z)
// Which makes it trivial to rewrite b using a lowering rule.
function convert_ppc64_op_to_op_cc(mutable op: &Value) -> &Value {
    let cc_op_map = {
        OP_PPC64_ADD: OP_PPC64_ADDCC,
        OP_PPC64_AD_DCONST: OP_PPC64_ADDC_CCONST,
        OP_PPC64_AND: OP_PPC64_ANDCC,
        OP_PPC64_ANDN: OP_PPC64_ANDNCC,
        OP_PPC64_AN_DCONST: OP_PPC64_ANDC_CCONST,
        OP_PPC64_CNTLZD: OP_PPC64_CNTLZDCC,
        OP_PPC64_MULHDU: OP_PPC64_MULHDUCC,
        OP_PPC64_NEG: OP_PPC64_NEGCC,
        OP_PPC64_NOR: OP_PPC64_NORCC,
        OP_PPC64_OR: OP_PPC64_ORCC,
        OP_PPC64_RLDICL: OP_PPC64_RLDICLCC,
        OP_PPC64_SUB: OP_PPC64_SUBCC,
        OP_PPC64_XOR: OP_PPC64_XORCC,
    }
    let mutable b = op.block
    let mutable op_cc = b.new_value0_i(op.pos, cc_op_map[op.op], types::new_tuple(op.type, types::type_flags), op.aux_int)
    op_cc.add_args(op.args...)
    op.reset(OP_SELECT0)
    op.add_args(op_cc)
    return op
}

//go:linkname convert_ppc64_rldicl_andccconst cmd/compile/internal/ssa.convertPPC64RldiclAndccconst
// Try converting a RLDICL to ANDCC. If successful, return the mask otherwise 0.
function convert_ppc64_rldicl_andccconst(sauxint: int64) -> int64 {
    let (r, _, _, mask) = decode_ppc64_rotate_mask(sauxint)
    if r != 0 or mask & 0xFFFF != mask {
        return 0
    }
    return mask as int64
}

//go:linkname rotate_left32 cmd/compile/internal/ssa.rotateLeft32
// Convenience function to rotate a 32 bit constant value by another constant.
function rotate_left32(v: int64, rotate: int64) -> int64 {
    return bits::rotate_left32(v as uint32, rotate as integer) as int64
}

//go:linkname rotate_right64 cmd/compile/internal/ssa.rotateRight64
function rotate_right64(v: int64, rotate: int64) -> int64 {
    return bits::rotate_left64(v as uint64, (-rotate) as integer) as int64
}

//go:linkname arm_bf_aux_int cmd/compile/internal/ssa.armBFAuxInt
// encodes the lsb and width for arm(64) bitfield ops into the expected auxInt format.
function arm_bf_aux_int(lsb: int64, width: int64) -> Arm64BitField {
    if lsb < 0 or lsb > 63 {
        panic("ARM(64) bit field lsb constant out of range")
    }
    if width < 1 or lsb + width > 64 {
        panic("ARM(64) bit field width constant out of range")
    }
    return (width | (lsb << 8)) as Arm64BitField
}

// returns the lsb part of the auxInt field of arm64 bitfield ops.
function (bfc: Arm64BitField).lsb() -> int64 {
    return ((bfc as uint64) >> 8) as int64
}

// returns the width part of the auxInt field of arm64 bitfield ops.
function (bfc: Arm64BitField).width() -> int64 {
    return (bfc as int64) & 0xff
}

//go:linkname is_arm64_bf_mask cmd/compile/internal/ssa.isARM64BFMask
// checks if mask >> rshift applied at lsb is a valid arm64 bitfield op mask.
function is_arm64_bf_mask(lsb: int64, mask: int64, rshift: int64) -> boolean {
    let shifted_mask = ((mask as uint64) >> (rshift as uint64)) as int64
    return shifted_mask != 0 and is_power_of_two(shifted_mask + 1) and nto(shifted_mask) + lsb < 64
}

//go:linkname arm64_bf_width cmd/compile/internal/ssa.arm64BFWidth
// returns the bitfield width of mask >> rshift for arm64 bitfield ops.
function arm64_bf_width(mask: int64, rshift: int64) -> int64 {
    let shifted_mask = ((mask as uint64) >> (rshift as uint64)) as int64
    if shifted_mask == 0 {
        panic("ARM64 BF mask is zero")
    }
    return nto(shifted_mask)
}

//go:linkname arm64_conditional_params_aux_int cmd/compile/internal/ssa.arm64ConditionalParamsAuxInt
// encodes condition code and NZCV flags into result.
function arm64_conditional_params_aux_int(cond: Op, nzcv: uint8) -> Arm64ConditionalParams {
    if cond < OP_ARM64_EQUAL or cond > OP_ARM64_GREATER_EQUAL_U {
        panic("Wrong conditional operation")
    }
    if nzcv & 0x0f != nzcv {
        panic("Wrong value of NZCV flag")
    }
    return Arm64ConditionalParams { cond_field: cond, nzcv_field: nzcv, const_value_field: 0, ind: false }
}

//go:linkname arm64_conditional_params_aux_int_with_value cmd/compile/internal/ssa.arm64ConditionalParamsAuxIntWithValue
// encodes condition code, NZCV flags and constant value into auxint.
function arm64_conditional_params_aux_int_with_value(cond: Op, nzcv: uint8, value: uint8) -> Arm64ConditionalParams {
    if value & 0x1f != value {
        panic("Wrong value of constant")
    }
    let mutable params = arm64_conditional_params_aux_int(cond, nzcv)
    params.const_value_field = value
    params.ind = true
    return params
}

// extracts condition code from auxint.
export function (cond_params: Arm64ConditionalParams).cond() -> Op {
    return cond_params.cond_field
}

// extracts NZCV flags from auxint.
export function (cond_params: Arm64ConditionalParams).nzcv() -> int64 {
    return cond_params.nzcv_field as int64
}

// extracts constant value from auxint if present.
export function (cond_params: Arm64ConditionalParams).const_value() -> (int64, boolean) {
    return (cond_params.const_value_field as int64, cond_params.ind)
}

// registerizable reports whether t is a primitive type that fits in
// a register. It assumes float64 values will always fit into registers
// even if that isn't strictly true.
function registerizable(b: &Block, mutable typ: &types::Type) -> boolean {
    if typ.is_ptr_shaped() or typ.is_float() or typ.is_boolean() {
        return true
    }
    if typ.is_integer() {
        return typ.size() <= b.func.config.reg_size
    }
    return false
}

//go:linkname need_race_cleanup cmd/compile/internal/ssa.needRaceCleanup
// need_race_cleanup reports whether this call to racefuncenter/exit isn't needed.
function need_race_cleanup(sym: &AuxCall, mutable v: &Value) -> boolean {
    let f = v.block.func
    if not f.config.race {
        return false
    }
    if not is_same_call(sym, "runtime.racefuncenter") and not is_same_call(sym, "runtime.racefuncexit") {
        return false
    }
    for b in f.blocks {
        for v in b.values {
            when v.op is {
                OP_STATIC_CALL | OP_STATIC_LE_CALL => {
                    let s = (assert_as<&AuxCall>(v.aux)).fn.string()
                    when s is {
                        "runtime.racefuncenter" | "runtime.racefuncexit" | "runtime.panicdivide" | "runtime.panicwrap" | "runtime.panicshift" => {
                            continue
                        }
                    }
                    return false
                }
                OP_PANIC_BOUNDS | OP_PANIC_EXTEND => {
                }
                OP_CLOSURE_CALL | OP_INTER_CALL | OP_CLOSURE_LE_CALL | OP_INTER_LE_CALL => {
                    return false
                }
            }
        }
    }
    if is_same_call(sym, "runtime.racefuncenter") {
        if v.args[0].op != OP_STORE {
            if v.op == OP_STATIC_LE_CALL {
                return true
            }
            return false
        }
        let mem = v.args[0].args[2]
        v.args[0].reset(OP_COPY)
        v.args[0].add_arg(mem)
    }
    return true
}

//go:linkname sym_is_ro cmd/compile/internal/ssa.symIsRO
// sym_is_ro reports whether sym is a read-only global.
function sym_is_ro(sym: Sym) -> boolean {
    let lsym = assert_as<&obj::LSym>(sym)
    return lsym.type == objabi::SRODATA and lsym.r.length() == 0
}

//go:linkname sym_is_ro_zero cmd/compile/internal/ssa.symIsROZero
// sym_is_ro_zero reports whether sym is a read-only global whose data contains all zeros.
function sym_is_ro_zero(sym: Sym) -> boolean {
    let lsym = assert_as<&obj::LSym>(sym)
    if lsym.type != objabi::SRODATA or lsym.r.length() != 0 {
        return false
    }
    for b in lsym.p {
        if b != 0 {
            return false
        }
    }
    return true
}

//go:linkname is_fixed_load cmd/compile/internal/ssa.isFixedLoad
// is_fixed_load returns true if the load can be resolved to fixed address or constant,
// and can be rewritten by rewriteFixedLoad.
function is_fixed_load(mutable v: &Value, sym: Sym, off: int64) -> boolean {
    let mutable lsym = assert_as<&obj::LSym>(sym)
    if (v.type.is_ptr_shaped() or v.type.is_uintptr()) and lsym.type == objabi::SRODATA {
        for r in lsym.r {
            if (r.type == objabi::R_ADDR or r.type == objabi::R_WEAKADDR) and r.off as int64 == off and r.add == 0 {
                return true
            }
        }
        return false
    }
    {
        let ti = lsym.type_info()
        if ti != nil {
            let mutable t = assert_as<&types::Type>(ti.type)
            for f in rttype::type_val.fields() {
                if f.offset == off and copy_compatible_type(v.type, f.type) {
                    when f.sym.name is {
                        "Size_" | "PtrBytes" | "Hash" | "Kind_" | "GCData" => {
                            return true
                        }
                        _ => {
                            return false
                        }
                    }
                }
            }
            if t.is_ptr() and off == rttype::ptr_type.offset_of("Elem") {
                return true
            }
            return false
        }
    }
    return false
}

//go:linkname rewrite_fixed_load cmd/compile/internal/ssa.rewriteFixedLoad
// rewrite_fixed_load rewrites a load to a fixed address or constant, if isFixedLoad returns true.
function rewrite_fixed_load(mutable v: &Value, sym: Sym, sb: &Value, off: int64) -> &Value {
    let b = v.block
    let f = b.func
    let mutable lsym = assert_as<&obj::LSym>(sym)
    if (v.type.is_ptr_shaped() or v.type.is_uintptr()) and lsym.type == objabi::SRODATA {
        for r in lsym.r {
            if (r.type == objabi::R_ADDR or r.type == objabi::R_WEAKADDR) and r.off as int64 == off and r.add == 0 {
                if r.sym.is_go_type() {
                    reflectdata::mark_type_sym_used_in_interface(r.sym, f.fe.func().linksym())
                } else if strings::has_prefix(r.sym.name, "go:itab") {
                    reflectdata::mark_type_sym_used_in_interface(r.sym, f.fe.func().linksym())
                }
                v.reset(OP_ADDR)
                v.aux = sym_to_aux(r.sym)
                v.add_arg(sb)
                return v
            }
        }
        base::fatalf("fixedLoad data not known for %s:%d", sym, off)
    }
    {
        let ti = lsym.type_info()
        if ti != nil {
            let mutable t = assert_as<&types::Type>(ti.type)
            let mutable ptr_sized_op_const = OP_CONST64
            if f.config.ptr_size == 4 {
                ptr_sized_op_const = OP_CONST32
            }
            for f in rttype::type_val.fields() {
                if f.offset == off and copy_compatible_type(v.type, f.type) {
                    when f.sym.name is {
                        "Size_" => {
                            v.reset(ptr_sized_op_const)
                            v.aux_int = t.size()
                            return v
                        }
                        "PtrBytes" => {
                            v.reset(ptr_sized_op_const)
                            v.aux_int = types::ptr_data_size(t)
                            return v
                        }
                        "Hash" => {
                            v.reset(OP_CONST32)
                            v.aux_int = types::type_hash(t) as int32 as int64
                            return v
                        }
                        "Kind_" => {
                            v.reset(OP_CONST8)
                            v.aux_int = reflectdata::abi_kind_of_type(t) as int8 as int64
                            return v
                        }
                        "GCData" => {
                            let (gcdata, _) = reflectdata::gc_sym(t, true)
                            v.reset(OP_ADDR)
                            v.aux = sym_to_aux(gcdata)
                            v.add_arg(sb)
                            return v
                        }
                        _ => {
                            base::fatalf("unknown field %s for fixedLoad of %s at offset %d", f.sym.name, lsym.name, off)
                        }
                    }
                }
            }
            if t.is_ptr() and off == rttype::ptr_type.offset_of("Elem") {
                let elem_sym = reflectdata::type_linksym(t.elem())
                reflectdata::mark_type_sym_used_in_interface(elem_sym, f.fe.func().linksym())
                v.reset(OP_ADDR)
                v.aux = sym_to_aux(elem_sym)
                v.add_arg(sb)
                return v
            }
            base::fatalf("fixedLoad data not known for %s:%d", sym, off)
        }
    }
    base::fatalf("fixedLoad data not known for %s:%d", sym, off)
    return nil
}

// read8 reads one byte from the read-only global sym at offset off.
function read8(sym: Sym, off: int64) -> uint8 {
    let lsym = assert_as<&obj::LSym>(sym)
    if off >= lsym.p.length() as int64 or off < 0 {
        return 0
    }
    return lsym.p[off]
}

// read16 reads two bytes from the read-only global sym at offset off.
function read16(sym: Sym, off: int64, byteorder: binary::ByteOrder) -> uint16 {
    let lsym = assert_as<&obj::LSym>(sym)
    let mutable src: [byte] = nil
    if 0 <= off and off < lsym.p.length() as int64 {
        src = lsym.p[off..]
    }
    let buf = ([byte])::with_length(2)
    buf.copy_from(src)
    return byteorder.uint16(buf)
}

// read32 reads four bytes from the read-only global sym at offset off.
function read32(sym: Sym, off: int64, byteorder: binary::ByteOrder) -> uint32 {
    let lsym = assert_as<&obj::LSym>(sym)
    let mutable src: [byte] = nil
    if 0 <= off and off < lsym.p.length() as int64 {
        src = lsym.p[off..]
    }
    let buf = ([byte])::with_length(4)
    buf.copy_from(src)
    return byteorder.uint32(buf)
}

// read64 reads eight bytes from the read-only global sym at offset off.
function read64(sym: Sym, off: int64, byteorder: binary::ByteOrder) -> uint64 {
    let lsym = assert_as<&obj::LSym>(sym)
    let mutable src: [byte] = nil
    if 0 <= off and off < lsym.p.length() as int64 {
        src = lsym.p[off..]
    }
    let buf = ([byte])::with_length(8)
    buf.copy_from(src)
    return byteorder.uint64(buf)
}

//go:linkname sequential_addresses cmd/compile/internal/ssa.sequentialAddresses
// sequential_addresses reports true if it can prove that x + n == y
function sequential_addresses(x: &Value, y: &Value, n: int64) -> boolean {
    if x == y and n == 0 {
        return true
    }
    if x.op == OP386_ADDL and y.op == OP386_LEAL1 and y.aux_int == n and y.aux == nil and ((x.args[0] == y.args[0] and x.args[1] == y.args[1]) or (x.args[0] == y.args[1] and x.args[1] == y.args[0])) {
        return true
    }
    if x.op == OP386_LEAL1 and y.op == OP386_LEAL1 and y.aux_int == x.aux_int + n and x.aux == y.aux and ((x.args[0] == y.args[0] and x.args[1] == y.args[1]) or (x.args[0] == y.args[1] and x.args[1] == y.args[0])) {
        return true
    }
    if x.op == OP_AMD64_ADDQ and y.op == OP_AMD64_LEAQ1 and y.aux_int == n and y.aux == nil and ((x.args[0] == y.args[0] and x.args[1] == y.args[1]) or (x.args[0] == y.args[1] and x.args[1] == y.args[0])) {
        return true
    }
    if x.op == OP_AMD64_LEAQ1 and y.op == OP_AMD64_LEAQ1 and y.aux_int == x.aux_int + n and x.aux == y.aux and ((x.args[0] == y.args[0] and x.args[1] == y.args[1]) or (x.args[0] == y.args[1] and x.args[1] == y.args[0])) {
        return true
    }
    return false
}

// FlagConstant represents the result of a compile-time comparison.
// The sense of these flags does not necessarily represent the hardware's notion
// of a flags register - these are just a compile-time construct.
// We happen to match the semantics to those of arm/arm64.
// Note that these semantics differ from x86: the carry flag has the opposite
// sense on a subtraction!
// On amd64, C=1 represents a borrow, e.g. SBB on amd64 does x - y - C.
// On arm64, C=0 represents a borrow, e.g. SBC on arm64 does x - y - ^C.
// (because it does x + ^y + C).
// See https://en.wikipedia.org/wiki/Carry_flag#Vs._borrow_flag
type FlagConstant = uint8

// FlagConstant.n reports whether the result of an operation is negative (high bit set).
export function (fc: FlagConstant).n() -> boolean {
    return fc & 1 != 0
}

// FlagConstant.z reports whether the result of an operation is 0.
export function (fc: FlagConstant).z() -> boolean {
    return fc & 2 != 0
}

// FlagConstant.c reports whether an unsigned add overflowed (carry), or an
// unsigned subtract did not underflow (borrow).
export function (fc: FlagConstant).c() -> boolean {
    return fc & 4 != 0
}

// FlagConstant.v reports whether a signed operation overflowed or underflowed.
export function (fc: FlagConstant).v() -> boolean {
    return fc & 8 != 0
}

function (fc: FlagConstant).eq() -> boolean {
    return fc.z()
}

function (fc: FlagConstant).ne() -> boolean {
    return not fc.z()
}

function (fc: FlagConstant).lt() -> boolean {
    return fc.n() != fc.v()
}

function (fc: FlagConstant).le() -> boolean {
    return fc.z() or fc.lt()
}

function (fc: FlagConstant).gt() -> boolean {
    return not fc.z() and fc.ge()
}

function (fc: FlagConstant).ge() -> boolean {
    return fc.n() == fc.v()
}

function (fc: FlagConstant).ult() -> boolean {
    return not fc.c()
}

function (fc: FlagConstant).ule() -> boolean {
    return fc.z() or fc.ult()
}

function (fc: FlagConstant).ugt() -> boolean {
    return not fc.z() and fc.uge()
}

function (fc: FlagConstant).uge() -> boolean {
    return fc.c()
}

function (fc: FlagConstant).lt_noov() -> boolean {
    return fc.lt() and not fc.v()
}

function (fc: FlagConstant).le_noov() -> boolean {
    return fc.le() and not fc.v()
}

function (fc: FlagConstant).gt_noov() -> boolean {
    return fc.gt() and not fc.v()
}

function (fc: FlagConstant).ge_noov() -> boolean {
    return fc.ge() and not fc.v()
}

export function (fc: FlagConstant).string() -> string {
    return fmt::sprintf("N=%v,Z=%v,C=%v,V=%v", fc.n(), fc.z(), fc.c(), fc.v())
}

struct FlagConstantBuilder {
    export n: boolean,
    export z: boolean,
    export c: boolean,
    export v: boolean,
}

function (fcs: FlagConstantBuilder).encode() -> FlagConstant {
    let mutable fc: FlagConstant = 0
    if fcs.n {
        fc |= 1
    }
    if fcs.z {
        fc |= 2
    }
    if fcs.c {
        fc |= 4
    }
    if fcs.v {
        fc |= 8
    }
    return fc
}

//go:linkname add_flags64 cmd/compile/internal/ssa.addFlags64
// add_flags64 returns the flags that would be set from computing x+y.
function add_flags64(x: int64, y: int64) -> FlagConstant {
    let mutable fcb = FlagConstantBuilder {}
    fcb.z = x + y == 0
    fcb.n = x + y < 0
    fcb.c = (x + y) as uint64 < x as uint64
    fcb.v = (x >= 0 and y >= 0 and x + y < 0) or (x < 0 and y < 0 and x + y >= 0)
    return fcb.encode()
}

//go:linkname sub_flags64 cmd/compile/internal/ssa.subFlags64
// sub_flags64 returns the flags that would be set from computing x-y.
function sub_flags64(x: int64, y: int64) -> FlagConstant {
    let mutable fcb = FlagConstantBuilder {}
    fcb.z = x - y == 0
    fcb.n = x - y < 0
    fcb.c = y as uint64 <= x as uint64
    fcb.v = (x >= 0 and y < 0 and x - y < 0) or (x < 0 and y >= 0 and x - y >= 0)
    return fcb.encode()
}

//go:linkname add_flags32 cmd/compile/internal/ssa.addFlags32
// add_flags32 returns the flags that would be set from computing x+y.
function add_flags32(x: int32, y: int32) -> FlagConstant {
    let mutable fcb = FlagConstantBuilder {}
    fcb.z = x + y == 0
    fcb.n = x + y < 0
    fcb.c = (x + y) as uint32 < x as uint32
    fcb.v = (x >= 0 and y >= 0 and x + y < 0) or (x < 0 and y < 0 and x + y >= 0)
    return fcb.encode()
}

//go:linkname sub_flags32 cmd/compile/internal/ssa.subFlags32
// sub_flags32 returns the flags that would be set from computing x-y.
function sub_flags32(x: int32, y: int32) -> FlagConstant {
    let mutable fcb = FlagConstantBuilder {}
    fcb.z = x - y == 0
    fcb.n = x - y < 0
    fcb.c = y as uint32 <= x as uint32
    fcb.v = (x >= 0 and y < 0 and x - y < 0) or (x < 0 and y >= 0 and x - y >= 0)
    return fcb.encode()
}

//go:linkname logic_flags64 cmd/compile/internal/ssa.logicFlags64
// logic_flags64 returns flags set to the sign/zeroness of x.
// C and V are set to false.
function logic_flags64(x: int64) -> FlagConstant {
    let mutable fcb = FlagConstantBuilder {}
    fcb.z = x == 0
    fcb.n = x < 0
    return fcb.encode()
}

//go:linkname logic_flags32 cmd/compile/internal/ssa.logicFlags32
// logic_flags32 returns flags set to the sign/zeroness of x.
// C and V are set to false.
function logic_flags32(x: int32) -> FlagConstant {
    let mutable fcb = FlagConstantBuilder {}
    fcb.z = x == 0
    fcb.n = x < 0
    return fcb.encode()
}

//go:linkname make_jump_table_sym cmd/compile/internal/ssa.makeJumpTableSym
function make_jump_table_sym(b: &Block) -> &obj::LSym {
    let mutable s = base::ctxt.lookup(fmt::sprintf("%s.jump%d", b.func.fe.func().l_sym.name, b.id))
    s.attribute.set(obj::ATTR_STATIC, true)
    return s
}

//go:linkname can_rotate cmd/compile/internal/ssa.canRotate
// can_rotate reports whether the architecture supports
// rotates of integer registers with the given number of bits.
function can_rotate(c: &Config, bits: int64) -> boolean {
    if bits > c.ptr_size * 8 {
        return false
    }
    when c.arch is {
        "386" | "amd64" | "arm64" | "loong64" | "riscv64" => {
            return true
        }
        "arm" | "s390x" | "ppc64" | "ppc64le" | "wasm" => {
            return bits >= 32
        }
        _ => {
            return false
        }
    }
}

//go:linkname is_arm64bitcon cmd/compile/internal/ssa.isARM64bitcon
// is_arm64bitcon reports whether a constant can be encoded into a logical instruction.
function is_arm64bitcon(mutable x: uint64) -> boolean {
    if x == (1 << 64) - 1 or x == 0 {
        return false
    }
    when {
        x != ((x >> 32) | (x << 32)) => {
        }
        x != ((x >> 16) | (x << 48)) => {
            x = x as int32 as int64 as uint64
        }
        x != ((x >> 8) | (x << 56)) => {
            x = x as int16 as int64 as uint64
        }
        x != ((x >> 4) | (x << 60)) => {
            x = x as int8 as int64 as uint64
        }
        _ => {
            return true
        }
    }
    return sequence_of_ones(x) or sequence_of_ones(~x)
}

//go:linkname sequence_of_ones cmd/compile/internal/ssa.sequenceOfOnes
// sequence_of_ones tests whether a constant is a sequence of ones in binary, with leading and trailing zeros.
function sequence_of_ones(x: uint64) -> boolean {
    let mutable y = x & -x
    y += x
    return (y - 1) & y == 0
}

//go:linkname is_arm64addcon cmd/compile/internal/ssa.isARM64addcon
// is_arm64addcon reports whether x can be encoded as the immediate value in an ADD or SUB instruction.
function is_arm64addcon(mutable v: int64) -> boolean {
    if v < 0 {
        return false
    }
    if v & 0xFFF == 0 {
        v >>= 12
    }
    return v <= 0xFFF
}

//go:linkname set_pos cmd/compile/internal/ssa.setPos
// set_pos sets the position of v to pos, then returns true.
// Useful for setting the result of a rewrite's position to
// something other than the default.
function set_pos(mutable v: &Value, pos: src::XPos) -> boolean {
    v.pos = pos
    return true
}

//go:linkname is_non_negative cmd/compile/internal/ssa.isNonNegative
// is_non_negative reports whether v is known to be greater or equal to zero.
// Note that this is pretty simplistic. The prove pass generates more detailed
// nonnegative information about values.
function is_non_negative(mutable v: &Value) -> boolean {
    if not v.type.is_integer() {
        v.fatalf("isNonNegative bad type: %v", v.type)
    }
    when v.op is {
        OP_CONST64 => {
            return v.aux_int >= 0
        }
        OP_CONST32 => {
            return v.aux_int as int32 >= 0
        }
        OP_CONST16 => {
            return v.aux_int as int16 >= 0
        }
        OP_CONST8 => {
            return v.aux_int as int8 >= 0
        }
        OP_STRING_LEN | OP_SLICE_LEN | OP_SLICE_CAP | OP_ZERO_EXT8TO64 | OP_ZERO_EXT16TO64 | OP_ZERO_EXT32TO64 | OP_ZERO_EXT8TO32 | OP_ZERO_EXT16TO32 | OP_ZERO_EXT8TO16 | OP_CTZ64 | OP_CTZ32 | OP_CTZ16 | OP_CTZ8 | OP_CTZ64_NON_ZERO | OP_CTZ32_NON_ZERO | OP_CTZ16_NON_ZERO | OP_CTZ8_NON_ZERO | OP_BIT_LEN64 | OP_BIT_LEN32 | OP_BIT_LEN16 | OP_BIT_LEN8 => {
            return true
        }
        OP_RSH64_UX64 | OP_RSH32_UX64 => {
            let by = v.args[1]
            return by.op == OP_CONST64 and by.aux_int > 0
        }
        OP_RSH64X64 | OP_RSH32X64 | OP_RSH8X64 | OP_RSH16X64 | OP_RSH32X32 | OP_RSH64X32 | OP_SIGN_EXT32TO64 | OP_SIGN_EXT16TO64 | OP_SIGN_EXT8TO64 | OP_SIGN_EXT16TO32 | OP_SIGN_EXT8TO32 => {
            return is_non_negative(v.args[0])
        }
        OP_AND64 | OP_AND32 | OP_AND16 | OP_AND8 => {
            return is_non_negative(v.args[0]) or is_non_negative(v.args[1])
        }
        OP_MOD64 | OP_MOD32 | OP_MOD16 | OP_MOD8 | OP_DIV64 | OP_DIV32 | OP_DIV16 | OP_DIV8 | OP_OR64 | OP_OR32 | OP_OR16 | OP_OR8 | OP_XOR64 | OP_XOR32 | OP_XOR16 | OP_XOR8 => {
            return is_non_negative(v.args[0]) and is_non_negative(v.args[1])
        }
    }
    return false
}

//go:linkname rewrite_struct_load cmd/compile/internal/ssa.rewriteStructLoad
function rewrite_struct_load(mutable v: &Value) -> &Value {
    let mutable b = v.block
    let ptr = v.args[0]
    let mem = v.args[1]
    let mutable t = v.type
    let mutable args = ([&Value])::with_length(t.num_fields())
    for i in 0..<args.length() {
        let mutable ft = t.field_type(i)
        let addr = b.new_value1_i(v.pos, OP_OFF_PTR, ft.ptr_to(), t.field_off(i), ptr)
        args[i] = b.new_value2(v.pos, OP_LOAD, ft, addr, mem)
    }
    v.reset(OP_STRUCT_MAKE)
    v.add_args(args...)
    return v
}

//go:linkname rewrite_struct_store cmd/compile/internal/ssa.rewriteStructStore
function rewrite_struct_store(v: &Value) -> &Value {
    let mutable b = v.block
    let dst = v.args[0]
    let x = v.args[1]
    if x.op != OP_STRUCT_MAKE {
        base::fatalf("invalid struct store: %v", x)
    }
    let mutable mem = v.args[2]
    let mutable t = x.type
    for (i, arg) in x.args {
        let mutable ft = t.field_type(i)
        let addr = b.new_value1_i(v.pos, OP_OFF_PTR, ft.ptr_to(), t.field_off(i), dst)
        mem = b.new_value3_a(v.pos, OP_STORE, types::type_mem, type_to_aux(ft), addr, arg, mem)
    }
    return mem
}

//go:linkname is_direct_and_comparable_type cmd/compile/internal/ssa.isDirectAndComparableType
// is_direct_and_comparable_type reports whether v represents a type
// (a *runtime._type) whose value is stored directly in an
// interface (i.e., is pointer or pointer-like) and is comparable.
function is_direct_and_comparable_type(v: &Value) -> boolean {
    return is_direct_and_comparable_type1(v)
}

//go:linkname is_direct_and_comparable_type1 cmd/compile/internal/ssa.isDirectAndComparableType1
// v is a type
function is_direct_and_comparable_type1(v: &Value) -> boolean {
    when v.op is {
        OP_I_TAB => {
            return is_direct_and_comparable_type2(v.args[0])
        }
        OP_ADDR => {
            let mutable lsym = assert_as<&obj::LSym>(v.aux)
            {
                let ti = lsym.type_info()
                if ti != nil {
                    let t = assert_as<&types::Type>(ti.type)
                    return types::is_direct_iface(t) and types::is_comparable(t)
                }
            }
        }
    }
    return false
}

//go:linkname is_direct_and_comparable_type2 cmd/compile/internal/ssa.isDirectAndComparableType2
// v is an empty interface
function is_direct_and_comparable_type2(v: &Value) -> boolean {
    when v.op is {
        OP_I_MAKE => {
            return is_direct_and_comparable_type1(v.args[0])
        }
    }
    return false
}

//go:linkname is_direct_and_comparable_iface cmd/compile/internal/ssa.isDirectAndComparableIface
// is_direct_and_comparable_iface reports whether v represents an itab
// (a *runtime._itab) for a type whose value is stored directly
// in an interface (i.e., is pointer or pointer-like) and is comparable.
function is_direct_and_comparable_iface(v: &Value) -> boolean {
    return is_direct_and_comparable_iface1(v, 9)
}

//go:linkname is_direct_and_comparable_iface1 cmd/compile/internal/ssa.isDirectAndComparableIface1
// v is an itab
function is_direct_and_comparable_iface1(v: &Value, depth: integer) -> boolean {
    if depth == 0 {
        return false
    }
    when v.op is {
        OP_I_TAB => {
            return is_direct_and_comparable_iface2(v.args[0], depth - 1)
        }
        OP_ADDR => {
            let mutable lsym = assert_as<&obj::LSym>(v.aux)
            {
                let ii = lsym.itab_info()
                if ii != nil {
                    let t = assert_as<&types::Type>(ii.type)
                    return types::is_direct_iface(t) and types::is_comparable(t)
                }
            }
        }
        OP_CONST_NIL => {
            return true
        }
    }
    return false
}

//go:linkname is_direct_and_comparable_iface2 cmd/compile/internal/ssa.isDirectAndComparableIface2
// v is an interface
function is_direct_and_comparable_iface2(v: &Value, depth: integer) -> boolean {
    if depth == 0 {
        return false
    }
    when v.op is {
        OP_I_MAKE => {
            return is_direct_and_comparable_iface1(v.args[0], depth - 1)
        }
        OP_PHI => {
            for a in v.args {
                if not is_direct_and_comparable_iface2(a, depth - 1) {
                    return false
                }
            }
            return true
        }
    }
    return false
}

//go:linkname bits_add64 cmd/compile/internal/ssa.bitsAdd64
function bits_add64(x: int64, y: int64, carry: int64) -> struct { sum: int64, carry: int64 } {
    let mutable r = struct { sum: int64, carry: int64 } {}
    let (s, c) = bits::add64(x as uint64, y as uint64, carry as uint64)
    (r.sum, r.carry) = (s as int64, c as int64)
    return r
}

//go:linkname bits_mul_u64 cmd/compile/internal/ssa.bitsMulU64
function bits_mul_u64(x: int64, y: int64) -> struct { hi: int64, lo: int64 } {
    let mutable r = struct { hi: int64, lo: int64 } {}
    let (hi, lo) = bits::mul64(x as uint64, y as uint64)
    (r.hi, r.lo) = (hi as int64, lo as int64)
    return r
}

//go:linkname bits_mul_u32 cmd/compile/internal/ssa.bitsMulU32
function bits_mul_u32(x: int32, y: int32) -> struct { hi: int32, lo: int32 } {
    let mutable r = struct { hi: int32, lo: int32 } {}
    let (hi, lo) = bits::mul32(x as uint32, y as uint32)
    (r.hi, r.lo) = (hi as int32, lo as int32)
    return r
}

// flagify rewrites v which is (X ...) to (Select0 (Xflags ...)).
function flagify(mutable v: &Value) -> boolean {
    let mutable flag_version: Op = 0
    when v.op is {
        OP_AMD64_ADD_QCONST => {
            flag_version = OP_AMD64_ADD_QCONSTFLAGS
        }
        OP_AMD64_ADD_LCONST => {
            flag_version = OP_AMD64_ADD_LCONSTFLAGS
        }
        _ => {
            base::fatalf("can't flagify op %s", v.op)
        }
    }
    let mutable inner = v.copy_into(v.block)
    inner.op = flag_version
    inner.type = types::new_tuple(v.type, types::type_flags)
    v.reset(OP_SELECT0)
    v.add_arg(inner)
    return true
}

// PanicBoundsC contains a constant for a bounds failure.
export struct PanicBoundsC {
    export c: int64,
}

// PanicBoundsCC contains 2 constants for a bounds failure.
export struct PanicBoundsCC {
    export cx: int64,
    export cy: int64,
}

export function (p: PanicBoundsC).can_be_an_ssa_aux() {
}

export function (p: PanicBoundsCC).can_be_an_ssa_aux() {
}

//go:linkname aux_to_panic_bounds_c cmd/compile/internal/ssa.auxToPanicBoundsC
function aux_to_panic_bounds_c(i: Aux) -> PanicBoundsC {
    return assert_as<PanicBoundsC>(i)
}

//go:linkname aux_to_panic_bounds_cc cmd/compile/internal/ssa.auxToPanicBoundsCC
function aux_to_panic_bounds_cc(i: Aux) -> PanicBoundsCC {
    return assert_as<PanicBoundsCC>(i)
}

//go:linkname panic_bounds_c_to_aux cmd/compile/internal/ssa.panicBoundsCToAux
function panic_bounds_c_to_aux(p: PanicBoundsC) -> Aux {
    return p
}

//go:linkname panic_bounds_cc_to_aux cmd/compile/internal/ssa.panicBoundsCCToAux
function panic_bounds_cc_to_aux(p: PanicBoundsCC) -> Aux {
    return p
}

//go:linkname is_dict_arg_sym cmd/compile/internal/ssa.isDictArgSym
function is_dict_arg_sym(sym: Sym) -> boolean {
    return (assert_as<&ir::Name>(sym)).sym().name == typecheck::LOCAL_DICT_NAME
}

//go:linkname imake_of_struct_make cmd/compile/internal/ssa.imakeOfStructMake
// When v is (IMake typ (StructMake ...)), convert to
// (IMake typ arg) where arg is the pointer-y argument to
// the StructMake (there must be exactly one).
function imake_of_struct_make(mutable v: &Value) -> &Value {
    let mutable arg: &Value = nil
    for a in v.args[1].args {
        if a.type.size() > 0 {
            arg = a
            break
        }
    }
    return v.block.new_value2(v.pos, OP_I_MAKE, v.type, v.args[0], arg)
}

// bool2int converts bool to int: true to 1, false to 0
function bool2int(x: boolean) -> integer {
    let mutable b: integer = 0
    if x {
        b = 1
    }
    return b
}

//go:linkname rewrite_cond_select_into_math cmd/compile/internal/ssa.rewriteCondSelectIntoMath
// rewrite_cond_select_into_math reports whether x OP (y * constant) should be used instead of a CondSelect.
// x arbitrary, y in [0,1]
function rewrite_cond_select_into_math(config: &Config, op: Op, constant: int64) -> boolean {
    when config.arch is {
        "amd64" => {
            if constant == 1 {
                return true
            }
            when op is {
                OP_ADD64 | OP_ADD32 | OP_ADD16 | OP_ADD8 => {
                    when constant is {
                        2 | 4 | 8 => {
                            return true
                        }
                    }
                }
            }
        }
        "arm64" => {
            when op is {
                OP_ADD64 | OP_ADD32 | OP_ADD16 | OP_ADD8 => {
                    if constant == 1 {
                        return false
                    }
                    {
                        return is_power_of_two(constant as uint64)
                    }
                }
                OP_SUB64 | OP_SUB32 | OP_SUB16 | OP_SUB8 | OP_AND64 | OP_AND32 | OP_AND16 | OP_AND8 | OP_OR64 | OP_OR32 | OP_OR16 | OP_OR8 | OP_XOR64 | OP_XOR32 | OP_XOR16 | OP_XOR8 => {
                    return is_power_of_two(constant as uint64)
                }
                _ => {
                    if constant == 1 {
                        return true
                    }
                }
            }
        }
        _ => {
            return constant == 1
        }
    }
    return false
}

//go:linkname add_to_sub cmd/compile/internal/ssa.addToSub
function add_to_sub(op: Op) -> Op {
    when op is {
        OP_ADD64 => {
            return OP_SUB64
        }
        OP_ADD32 => {
            return OP_SUB32
        }
        OP_ADD16 => {
            return OP_SUB16
        }
        OP_ADD8 => {
            return OP_SUB8
        }
        _ => {
            panic(fmt::sprintf("unexpected op %v", op))
        }
    }
}

//go:linkname modular_multiplicative_inverse cmd/compile/internal/ssa.modularMultiplicativeInverse
function modular_multiplicative_inverse(x: uint64) -> uint64 {
    let mutable y: uint64 = 0
    if x % 2 != 1 {
        panic("even numbers in a power-of-two modulus do not have a multiplicative inverse")
    }
    y = x
    y *= 2 - x * y
    y *= 2 - x * y
    y *= 2 - x * y
    y *= 2 - x * y
    y *= 2 - x * y
    return y
}
