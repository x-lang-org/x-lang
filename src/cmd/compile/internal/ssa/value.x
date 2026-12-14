// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/value.go
module ssa

import cmd.compile.internal.ir
import cmd.compile.internal.types
import cmd.internal.src
import fmt
import internal.buildcfg
import math
import sort
import strings
import unsafe as _

// A Value represents a value in the SSA representation of the program.
// The ID and Type fields must not be modified. The remainder may be modified
// if they preserve the value of the Value (e.g. changing a (mul 2 x) to an (add x x)).
export struct Value {
    export id: ID,
    export op: Op,
    export type: &types::Type,
    export aux_int: int64,
    export aux: Aux,
    export args: [&Value],
    export block: &Block,
    export pos: src::XPos,
    export uses: int32,
    export on_wasm_stack: boolean,
    export in_cache: boolean,
    argstorage: [&Value; 3],
}

// short form print. Just v#.
export function (v: &Value).string() -> string {
    if v == nil {
        return "nil"
    }
    return fmt::sprintf("v%d", v.id)
}

export function (mutable v: &Value).aux_int8() -> int8 {
    if opcode_table[v.op].aux_type != AUX_INT8 and opcode_table[v.op].aux_type != AUX_NAME_OFFSET_INT8 {
        v.fatalf("op %s doesn't have an int8 aux field", v.op)
    }
    return v.aux_int as int8
}

export function (mutable v: &Value).aux_u_int8() -> uint8 {
    if opcode_table[v.op].aux_type != AUX_U_INT8 {
        v.fatalf("op %s doesn't have a uint8 aux field", v.op)
    }
    return v.aux_int as uint8
}

export function (mutable v: &Value).aux_int16() -> int16 {
    if opcode_table[v.op].aux_type != AUX_INT16 {
        v.fatalf("op %s doesn't have an int16 aux field", v.op)
    }
    return v.aux_int as int16
}

export function (mutable v: &Value).aux_int32() -> int32 {
    if opcode_table[v.op].aux_type != AUX_INT32 {
        v.fatalf("op %s doesn't have an int32 aux field", v.op)
    }
    return v.aux_int as int32
}

// Value.aux_unsigned returns v.AuxInt as an unsigned value for OpConst*.
// v.AuxInt is always sign-extended to 64 bits, even if the
// represented value is unsigned. This undoes that sign extension.
export function (mutable v: &Value).aux_unsigned() -> uint64 {
    let c = v.aux_int
    when v.op is {
        OP_CONST64 => {
            return c as uint64
        }
        OP_CONST32 => {
            return c as uint32 as uint64
        }
        OP_CONST16 => {
            return c as uint16 as uint64
        }
        OP_CONST8 => {
            return c as uint8 as uint64
        }
    }
    v.fatalf("op %s isn't OpConst*", v.op)
    return 0
}

export function (mutable v: &Value).aux_float() -> float {
    if opcode_table[v.op].aux_type != AUX_FLOAT32 and opcode_table[v.op].aux_type != AUX_FLOAT64 {
        v.fatalf("op %s doesn't have a float aux field", v.op)
    }
    return math::float64frombits(v.aux_int as uint64)
}

export function (mutable v: &Value).aux_val_and_off() -> ValAndOff {
    if opcode_table[v.op].aux_type != AUX_SYM_VAL_AND_OFF {
        v.fatalf("op %s doesn't have a ValAndOff aux field", v.op)
    }
    return v.aux_int as ValAndOff
}

export function (mutable v: &Value).aux_arm64_bit_field() -> Arm64BitField {
    if opcode_table[v.op].aux_type != AUX_ARM64_BIT_FIELD {
        v.fatalf("op %s doesn't have a ARM64BitField aux field", v.op)
    }
    return v.aux_int as Arm64BitField
}

export function (mutable v: &Value).aux_arm64_conditional_params() -> Arm64ConditionalParams {
    if opcode_table[v.op].aux_type != AUX_ARM64_CONDITIONAL_PARAMS {
        v.fatalf("op %s doesn't have a ARM64ConditionalParams aux field", v.op)
    }
    return aux_int_to_arm64_conditional_params(v.aux_int)
}

export function (v: &Value).aux_size_and_align() -> (int64, int64) {
    return (v.aux_int, assert_as<Int64Aux>(v.aux) as int64)
}

// long form print.  v# = opcode <type> [aux] args [: reg] (names)
export function (mutable v: &Value).long_string() -> string {
    if v == nil {
        return "<NIL VALUE>"
    }
    let mutable s = fmt::sprintf("v%d = %s", v.id, v.op)
    s += " <" + v.type.string() + ">"
    s += v.aux_string()
    for a in v.args {
        s += fmt::sprintf(" %v", a)
    }
    if v.block == nil {
        return s
    }
    let r = v.block.func.reg_alloc
    if v.id as integer < r.length() and r[v.id] != nil {
        s += " : " + r[v.id].string()
    }
    {
        let mutable reg = v.block.func.temp_regs[v.id]
        if reg != nil {
            s += " tmp=" + reg.string()
        }
    }
    let mutable names: [string] = nil
    for (name, values) in v.block.func.named_values {
        for value in values {
            if value == v {
                names = names.appending(name.string())
                break
            }
        }
    }
    if names.length() != 0 {
        sort::strings(names)
        s += " (" + strings::join(names, ", ") + ")"
    }
    return s
}

function (mutable v: &Value).aux_string() -> string {
    when opcode_table[v.op].aux_type is {
        AUX_BOOL => {
            if v.aux_int == 0 {
                return " [false]"
            } else {
                return " [true]"
            }
        }
        AUX_INT8 => {
            return fmt::sprintf(" [%d]", v.aux_int8())
        }
        AUX_INT16 => {
            return fmt::sprintf(" [%d]", v.aux_int16())
        }
        AUX_INT32 => {
            return fmt::sprintf(" [%d]", v.aux_int32())
        }
        AUX_INT64 | AUX_INT128 => {
            return fmt::sprintf(" [%d]", v.aux_int)
        }
        AUX_U_INT8 => {
            return fmt::sprintf(" [%d]", v.aux_u_int8())
        }
        AUX_ARM64_BIT_FIELD => {
            let lsb = v.aux_arm64_bit_field().lsb()
            let width = v.aux_arm64_bit_field().width()
            return fmt::sprintf(" [lsb=%d,width=%d]", lsb, width)
        }
        AUX_ARM64_CONDITIONAL_PARAMS => {
            let params = v.aux_arm64_conditional_params()
            let cond = params.cond()
            let nzcv = params.nzcv()
            let (imm, ok) = params.const_value()
            if ok {
                return fmt::sprintf(" [cond=%s,nzcv=%d,imm=%d]", cond, nzcv, imm)
            }
            return fmt::sprintf(" [cond=%s,nzcv=%d]", cond, nzcv)
        }
        AUX_FLOAT32 | AUX_FLOAT64 => {
            return fmt::sprintf(" [%g]", v.aux_float())
        }
        AUX_STRING => {
            return fmt::sprintf(" {%q}", v.aux)
        }
        AUX_SYM | AUX_CALL | AUX_TYP => {
            if v.aux != nil {
                return fmt::sprintf(" {%v}", v.aux)
            }
            return ""
        }
        AUX_SYM_OFF | AUX_CALL_OFF | AUX_TYP_SIZE | AUX_NAME_OFFSET_INT8 => {
            let mutable s = ""
            if v.aux != nil {
                s = fmt::sprintf(" {%v}", v.aux)
            }
            if v.aux_int != 0 or opcode_table[v.op].aux_type == AUX_NAME_OFFSET_INT8 {
                s += fmt::sprintf(" [%v]", v.aux_int)
            }
            return s
        }
        AUX_SYM_VAL_AND_OFF => {
            let mutable s = ""
            if v.aux != nil {
                s = fmt::sprintf(" {%v}", v.aux)
            }
            return s + fmt::sprintf(" [%s]", v.aux_val_and_off())
        }
        AUX_C_COP => {
            return fmt::sprintf(" [%s]", v.aux_int as Op)
        }
        AUX_S390_XCC_MASK | AUX_S390_X_ROTATE_PARAMS => {
            return fmt::sprintf(" {%v}", v.aux)
        }
        AUX_FLAG_CONSTANT => {
            return fmt::sprintf("[%s]", v.aux_int as FlagConstant)
        }
        AUX_SIZE_AND_ALIGN => {
            return fmt::sprintf(" [size=%d] {align=%d}", v.aux_int, v.aux)
        }
        AUX_NONE => {
            return ""
        }
        _ => {
            return fmt::sprintf("[auxtype=%d AuxInt=%d Aux=%v]", opcode_table[v.op].aux_type, v.aux_int, v.aux)
        }
    }
}

// If/when midstack inlining is enabled (-l=4), the compiler gets both larger and slower.
// Not-inlining this method is a help (*Value.reset and *Block.NewValue0 are similar).
//go:noinline
export function (mutable v: &Value).add_arg(mutable w: &Value) {
    if v.args == nil {
        v.reset_args()
    }
    v.args = v.args.appending(w)
    w.uses += 1
}

//go:noinline
export function (mutable v: &Value).add_arg2(mutable w1: &Value, mutable w2: &Value) {
    if v.args == nil {
        v.reset_args()
    }
    v.args = v.args.appending_all([w1, w2])
    w1.uses += 1
    w2.uses += 1
}

//go:noinline
export function (mutable v: &Value).add_arg3(mutable w1: &Value, mutable w2: &Value, mutable w3: &Value) {
    if v.args == nil {
        v.reset_args()
    }
    v.args = v.args.appending_all([w1, w2, w3])
    w1.uses += 1
    w2.uses += 1
    w3.uses += 1
}

//go:noinline
export function (mutable v: &Value).add_arg4(mutable w1: &Value, mutable w2: &Value, mutable w3: &Value, mutable w4: &Value) {
    v.args = v.args.appending_all([w1, w2, w3, w4])
    w1.uses += 1
    w2.uses += 1
    w3.uses += 1
    w4.uses += 1
}

//go:noinline
export function (mutable v: &Value).add_arg5(mutable w1: &Value, mutable w2: &Value, mutable w3: &Value, mutable w4: &Value, mutable w5: &Value) {
    v.args = v.args.appending_all([w1, w2, w3, w4, w5])
    w1.uses += 1
    w2.uses += 1
    w3.uses += 1
    w4.uses += 1
    w5.uses += 1
}

//go:noinline
export function (mutable v: &Value).add_arg6(mutable w1: &Value, mutable w2: &Value, mutable w3: &Value, mutable w4: &Value, mutable w5: &Value, mutable w6: &Value) {
    v.args = v.args.appending_all([w1, w2, w3, w4, w5, w6])
    w1.uses += 1
    w2.uses += 1
    w3.uses += 1
    w4.uses += 1
    w5.uses += 1
    w6.uses += 1
}

export function (mutable v: &Value).add_args(a: [&Value]...) {
    if v.args == nil {
        v.reset_args()
    }
    v.args = v.args.extend(a)
    for x in a {
        x.uses += 1
    }
}

export function (mutable v: &Value).set_arg(i: integer, mutable w: &Value) {
    v.args[i].uses -= 1
    v.args[i] = w
    w.uses += 1
}

export function (mutable v: &Value).set_args1(a: &Value) {
    v.reset_args()
    v.add_arg(a)
}

export function (mutable v: &Value).set_args2(a: &Value, b: &Value) {
    v.reset_args()
    v.add_arg(a)
    v.add_arg(b)
}

export function (mutable v: &Value).set_args3(a: &Value, b: &Value, c: &Value) {
    v.reset_args()
    v.add_arg(a)
    v.add_arg(b)
    v.add_arg(c)
}

export function (mutable v: &Value).set_args4(a: &Value, b: &Value, c: &Value, d: &Value) {
    v.reset_args()
    v.add_arg(a)
    v.add_arg(b)
    v.add_arg(c)
    v.add_arg(d)
}

function (mutable v: &Value).reset_args() {
    for a in v.args {
        a.uses -= 1
    }
    v.argstorage[0] = nil
    v.argstorage[1] = nil
    v.argstorage[2] = nil
    v.args = v.argstorage[..<0]
}

// Value.reset is called from most rewrite rules.
// Allowing it to be inlined increases the size
// of cmd/compile by almost 10%, and slows it down.
//go:noinline
function (mutable v: &Value).reset(op: Op) {
    if v.in_cache {
        v.block.func.un_cache(v)
    }
    v.op = op
    v.reset_args()
    v.aux_int = 0
    v.aux = nil
}

// Value.invalidate_recursively marks a value as invalid (unused)
// and after decrementing reference counts on its Args,
// also recursively invalidates any of those whose use
// count goes to zero.  It returns whether any of the
// invalidated values was marked with IsStmt.
// BEWARE of doing this *before* you've applied intended
// updates to SSA.
function (mutable v: &Value).invalidate_recursively() -> boolean {
    let mutable lost_stmt = v.pos.is_stmt() == src::POS_IS_STMT
    if v.in_cache {
        v.block.func.un_cache(v)
    }
    v.op = OP_INVALID
    for a in v.args {
        a.uses -= 1
        if a.uses == 0 {
            let lost = a.invalidate_recursively()
            lost_stmt = lost or lost_stmt
        }
    }
    v.argstorage[0] = nil
    v.argstorage[1] = nil
    v.argstorage[2] = nil
    v.args = v.argstorage[..<0]
    v.aux_int = 0
    v.aux = nil
    return lost_stmt
}

// Value.copy_of is called from rewrite rules.
// It modifies v to be (Copy a).
//go:noinline
function (mutable v: &Value).copy_of(a: &Value) {
    if v == a {
        return
    }
    if v.in_cache {
        v.block.func.un_cache(v)
    }
    v.op = OP_COPY
    v.reset_args()
    v.add_arg(a)
    v.aux_int = 0
    v.aux = nil
    v.type = a.type
}

// Value.copy_into makes a new value identical to v and adds it to the end of b.
// unlike copyIntoWithXPos this does not check for v.Pos being a statement.
function (mutable v: &Value).copy_into(mutable b: &Block) -> &Value {
    let mutable c = b.new_value0(v.pos.with_not_stmt(), v.op, v.type)
    c.aux = v.aux
    c.aux_int = v.aux_int
    c.add_args(v.args...)
    for a in v.args {
        if a.type.is_memory() {
            v.fatalf("can't move a value with a memory arg %s", v.long_string())
        }
    }
    return c
}

// Value.copy_into_with_x_pos makes a new value identical to v and adds it to the end of b.
// The supplied position is used as the position of the new value.
// Because this is used for rematerialization, check for case that (rematerialized)
// input to value with position 'pos' carried a statement mark, and that the supplied
// position (of the instruction using the rematerialized value) is not marked, and
// preserve that mark if its line matches the supplied position.
function (mutable v: &Value).copy_into_with_x_pos(mutable b: &Block, mutable pos: src::XPos) -> &Value {
    if v.pos.is_stmt() == src::POS_IS_STMT and pos.is_stmt() != src::POS_IS_STMT and v.pos.same_file_and_line(pos) {
        pos = pos.with_is_stmt()
    }
    let mutable c = b.new_value0(pos, v.op, v.type)
    c.aux = v.aux
    c.aux_int = v.aux_int
    c.add_args(v.args...)
    for a in v.args {
        if a.type.is_memory() {
            v.fatalf("can't move a value with a memory arg %s", v.long_string())
        }
    }
    return c
}

export function (mutable v: &Value).logf(msg: string, args: [any]...) {
    v.block.logf(msg, args...)
}

export function (mutable v: &Value).log() -> boolean {
    return v.block.log()
}

export function (v: &Value).fatalf(msg: string, args: [any]...) {
    v.block.func.fe.fatalf(v.pos, msg, args...)
}

// Value.is_generic_int_const reports whether v is a generic integer constant.
function (v: &Value).is_generic_int_const() -> boolean {
    return v != nil and (v.op == OP_CONST64 or v.op == OP_CONST32 or v.op == OP_CONST16 or v.op == OP_CONST8)
}

// Value.result_reg returns the result register assigned to v, in cmd/internal/obj/$ARCH numbering.
// It is similar to Reg and Reg0, except that it is usable interchangeably for all Value Ops.
// If you know v.Op, using Reg or Reg0 (as appropriate) will be more efficient.
export function (mutable v: &Value).result_reg() -> int16 {
    let mutable reg = v.block.func.reg_alloc[v.id]
    if reg == nil {
        v.fatalf("nil reg for value: %s\n%s\n", v.long_string(), v.block.func)
    }
    {
        let (pair, ok) = try_as<LocPair>(reg)
        if ok {
            reg = pair[0]
        }
    }
    if reg == nil {
        v.fatalf("nil reg0 for value: %s\n%s\n", v.long_string(), v.block.func)
    }
    return (assert_as<&Register>(reg)).obj_num_field
}

// Value.reg returns the register assigned to v, in cmd/internal/obj/$ARCH numbering.
export function (mutable v: &Value).reg() -> int16 {
    let reg = v.block.func.reg_alloc[v.id]
    if reg == nil {
        v.fatalf("nil register for value: %s\n%s\n", v.long_string(), v.block.func)
    }
    return (assert_as<&Register>(reg)).obj_num_field
}

// Value.reg0 returns the register assigned to the first output of v, in cmd/internal/obj/$ARCH numbering.
export function (mutable v: &Value).reg0() -> int16 {
    let reg = assert_as<LocPair>(v.block.func.reg_alloc[v.id])[0]
    if reg == nil {
        v.fatalf("nil first register for value: %s\n%s\n", v.long_string(), v.block.func)
    }
    return (assert_as<&Register>(reg)).obj_num_field
}

// Value.reg1 returns the register assigned to the second output of v, in cmd/internal/obj/$ARCH numbering.
export function (mutable v: &Value).reg1() -> int16 {
    let reg = assert_as<LocPair>(v.block.func.reg_alloc[v.id])[1]
    if reg == nil {
        v.fatalf("nil second register for value: %s\n%s\n", v.long_string(), v.block.func)
    }
    return (assert_as<&Register>(reg)).obj_num_field
}

// Value.reg_tmp returns the temporary register assigned to v, in cmd/internal/obj/$ARCH numbering.
export function (mutable v: &Value).reg_tmp() -> int16 {
    let reg = v.block.func.temp_regs[v.id]
    if reg == nil {
        v.fatalf("nil tmp register for value: %s\n%s\n", v.long_string(), v.block.func)
    }
    return reg.obj_num_field
}

export function (mutable v: &Value).reg_name() -> string {
    let reg = v.block.func.reg_alloc[v.id]
    if reg == nil {
        v.fatalf("nil register for value: %s\n%s\n", v.long_string(), v.block.func)
    }
    return (assert_as<&Register>(reg)).name
}

// Value.memory_arg returns the memory argument for the Value.
// The returned value, if non-nil, will be memory-typed (or a tuple with a memory-typed second part).
// Otherwise, nil is returned.
export function (mutable v: &Value).memory_arg() -> &Value {
    if v.op == OP_PHI {
        v.fatalf("MemoryArg on Phi")
    }
    let na = v.args.length()
    if na == 0 {
        return nil
    }
    {
        let mutable m = v.args[na - 1]
        if m.type.is_memory() {
            return m
        }
    }
    return nil
}

// Value.lacking_pos indicates whether v is a value that is unlikely to have a correct
// position assigned to it.  Ignoring such values leads to more user-friendly positions
// assigned to nearby values and the blocks containing them.
export function (v: &Value).lacking_pos() -> boolean {
    return v.op == OP_VAR_DEF or v.op == OP_VAR_LIVE or v.op == OP_PHI or ((v.op == OP_FWD_REF or v.op == OP_COPY) and v.type == types::type_mem)
}

// Value.removeable reports whether the value v can be removed from the SSA graph entirely
// if its use count drops to 0.
function (mutable v: &Value).removeable() -> boolean {
    if v.type.is_void() {
        return false
    }
    if opcode_table[v.op].nil_check {
        return false
    }
    if v.type.is_memory() {
        return false
    }
    if v.op.has_side_effects() {
        return false
    }
    return true
}

//go:linkname auto_var cmd/compile/internal/ssa.AutoVar
// auto_var returns a *Name and int64 representing the auto variable and offset within it
// where v should be spilled.
export function auto_var(mutable v: &Value) -> (&ir::Name, int64) {
    {
        let (mutable loc, ok) = try_as<LocalSlot>(v.block.func.reg_alloc[v.id])
        if ok {
            if v.type.size() > loc.type.size() {
                v.fatalf("v%d: spill/restore type %v doesn't fit in slot type %v", v.id, v.type, loc.type)
            }
            return (loc.n, loc.off)
        }
    }
    let name_off = assert_as<&AuxNameOffset>(v.aux)
    return (name_off.name, name_off.offset)
}

//go:linkname can_ssa cmd/compile/internal/ssa.CanSSA
// can_ssa reports whether values of type t can be represented as a Value.
export function can_ssa(mutable t: &types::Type) -> boolean {
    types::calc_size(t)
    if t.is_simd() {
        return true
    }
    if t.size() == 0 {
        return true
    }
    let size_limit = (MAX_STRUCT * types::ptr_size) as int64
    if t.size() > size_limit {
        if not buildcfg::experiment.flags.simd {
            return false
        }
    }
    when t.kind() is {
        types::TARRAY => {
            if t.num_elem() <= 1 {
                return can_ssa(t.elem())
            }
            return false
        }
        types::TSTRUCT => {
            if types::is_direct_iface(t) {
                return true
            }
            if t.num_fields() > MAX_STRUCT {
                return false
            }
            for t1 in t.fields() {
                if not can_ssa(t1.type) {
                    return false
                }
            }
            if not buildcfg::experiment.flags.simd {
                return true
            }
            if t.size() <= size_limit {
                return true
            }
            let (i, f) = t.registers()
            return i + f <= MAX_STRUCT
        }
        _ => {
            return true
        }
    }
}

// Value.addr_sink_arg reports whether the idx'th argument is known
// to not propagate to the output value.
export function (v: &Value).addr_sink_arg(idx: integer) -> boolean {
    if idx == 0 {
        return opcode_table[v.op].addr_sink_arg0
    }
    if idx == 1 {
        return opcode_table[v.op].addr_sink_arg1
    }
    return false
}
