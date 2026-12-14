// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/check.go
module ssa

import cmd.compile.internal.ir
import cmd.internal.obj.s390x
import math
import math.bits
import unsafe as _

//go:linkname check_func cmd/compile/internal/ssa.checkFunc
// check_func checks invariants of f.
function check_func(mutable f: &Func) {
    let mutable block_mark = ([boolean])::with_length(f.num_blocks())
    let mutable value_mark = ([boolean])::with_length(f.num_values())
    for b in f.blocks {
        if block_mark[b.id] {
            f.fatalf("block %s appears twice in %s!", b, f.name)
        }
        block_mark[b.id] = true
        if b.func != f {
            f.fatalf("%s.Func=%s, want %s", b, b.func.name, f.name)
        }
        for (i, e) in b.preds {
            {
                let se = e.b.succs[e.i]
                if se.b != b or se.i != i {
                    f.fatalf("block pred/succ not crosslinked correctly %d:%s %d:%s", i, b, se.i, se.b)
                }
            }
        }
        for (i, e) in b.succs {
            {
                let pe = e.b.preds[e.i]
                if pe.b != b or pe.i != i {
                    f.fatalf("block succ/pred not crosslinked correctly %d:%s %d:%s", i, b, pe.i, pe.b)
                }
            }
        }
        when b.kind is {
            BLOCK_EXIT => {
                if b.succs.length() != 0 {
                    f.fatalf("exit block %s has successors", b)
                }
                if b.num_controls() != 1 {
                    f.fatalf("exit block %s has no control value", b)
                }
                if not b.controls[0].type.is_memory() {
                    f.fatalf("exit block %s has non-memory control value %s", b, b.controls[0].long_string())
                }
            }
            BLOCK_RET => {
                if b.succs.length() != 0 {
                    f.fatalf("ret block %s has successors", b)
                }
                if b.num_controls() != 1 {
                    f.fatalf("ret block %s has nil control", b)
                }
                if not b.controls[0].type.is_memory() {
                    f.fatalf("ret block %s has non-memory control value %s", b, b.controls[0].long_string())
                }
            }
            BLOCK_RET_JMP => {
                if b.succs.length() != 0 {
                    f.fatalf("retjmp block %s len(Succs)==%d, want 0", b, b.succs.length())
                }
                if b.num_controls() != 1 {
                    f.fatalf("retjmp block %s has nil control", b)
                }
                if not b.controls[0].type.is_memory() {
                    f.fatalf("retjmp block %s has non-memory control value %s", b, b.controls[0].long_string())
                }
            }
            BLOCK_PLAIN => {
                if b.succs.length() != 1 {
                    f.fatalf("plain block %s len(Succs)==%d, want 1", b, b.succs.length())
                }
                if b.num_controls() != 0 {
                    f.fatalf("plain block %s has non-nil control %s", b, b.controls[0].long_string())
                }
            }
            BLOCK_IF => {
                if b.succs.length() != 2 {
                    f.fatalf("if block %s len(Succs)==%d, want 2", b, b.succs.length())
                }
                if b.num_controls() != 1 {
                    f.fatalf("if block %s has no control value", b)
                }
                if not b.controls[0].type.is_boolean() {
                    f.fatalf("if block %s has non-bool control value %s", b, b.controls[0].long_string())
                }
            }
            BLOCK_DEFER => {
                if b.succs.length() != 2 {
                    f.fatalf("defer block %s len(Succs)==%d, want 2", b, b.succs.length())
                }
                if b.num_controls() != 1 {
                    f.fatalf("defer block %s has no control value", b)
                }
                if not b.controls[0].type.is_memory() {
                    f.fatalf("defer block %s has non-memory control value %s", b, b.controls[0].long_string())
                }
            }
            BLOCK_FIRST => {
                if b.succs.length() != 2 {
                    f.fatalf("plain/dead block %s len(Succs)==%d, want 2", b, b.succs.length())
                }
                if b.num_controls() != 0 {
                    f.fatalf("plain/dead block %s has a control value", b)
                }
            }
            BLOCK_JUMP_TABLE => {
                if b.num_controls() != 1 {
                    f.fatalf("jumpTable block %s has no control value", b)
                }
            }
        }
        if b.succs.length() != 2 and b.likely != BRANCH_UNKNOWN {
            f.fatalf("likeliness prediction %d for block %s with %d successors", b.likely, b, b.succs.length())
        }
        for v in b.values {
            let n_args = opcode_table[v.op].arg_len
            if n_args != -1 and v.args.length() as int32 != n_args {
                f.fatalf("value %s has %d args, expected %d", v.long_string(), v.args.length(), n_args)
            }
            let mutable can_have_aux = false
            let mutable can_have_aux_int = false
            when opcode_table[v.op].aux_type is {
                AUX_NONE => {
                }
                AUX_BOOL => {
                    if v.aux_int < 0 or v.aux_int > 1 {
                        f.fatalf("bad bool AuxInt value for %v", v)
                    }
                    can_have_aux_int = true
                }
                AUX_INT8 => {
                    if v.aux_int != v.aux_int as int8 as int64 {
                        f.fatalf("bad int8 AuxInt value for %v", v)
                    }
                    can_have_aux_int = true
                }
                AUX_INT16 => {
                    if v.aux_int != v.aux_int as int16 as int64 {
                        f.fatalf("bad int16 AuxInt value for %v", v)
                    }
                    can_have_aux_int = true
                }
                AUX_INT32 => {
                    if v.aux_int != v.aux_int as int32 as int64 {
                        f.fatalf("bad int32 AuxInt value for %v", v)
                    }
                    can_have_aux_int = true
                }
                AUX_INT64 | AUX_ARM64_BIT_FIELD | AUX_ARM64_CONDITIONAL_PARAMS => {
                    can_have_aux_int = true
                }
                AUX_INT128 => {
                }
                AUX_U_INT8 => {
                    if v.aux_int != v.aux_int as int8 as int64 {
                        f.fatalf("bad uint8 AuxInt value for %v, saw %d but need %d", v, v.aux_int, v.aux_int as int8 as int64)
                    }
                    can_have_aux_int = true
                }
                AUX_FLOAT32 => {
                    can_have_aux_int = true
                    if math::is_nan(v.aux_float()) {
                        f.fatalf("value %v has an AuxInt that encodes a NaN", v)
                    }
                    if not is_exact_float32(v.aux_float()) {
                        f.fatalf("value %v has an AuxInt value that is not an exact float32", v)
                    }
                }
                AUX_FLOAT64 => {
                    can_have_aux_int = true
                    if math::is_nan(v.aux_float()) {
                        f.fatalf("value %v has an AuxInt that encodes a NaN", v)
                    }
                }
                AUX_STRING => {
                    {
                        let (_, ok) = try_as<StringAux>(v.aux)
                        if not ok {
                            f.fatalf("value %v has Aux type %T, want string", v, v.aux)
                        }
                    }
                    can_have_aux = true
                }
                AUX_CALL_OFF => {
                    can_have_aux_int = true
                    {
                        {
                            let (ac, ok) = try_as<&AuxCall>(v.aux)
                            if ok {
                                if v.op == OP_STATIC_CALL and ac.fn == nil {
                                    f.fatalf("value %v has *AuxCall with nil Fn", v)
                                }
                            } else {
                                f.fatalf("value %v has Aux type %T, want *AuxCall", v, v.aux)
                            }
                        }
                        can_have_aux = true
                    }
                }
                AUX_CALL => {
                    {
                        let (ac, ok) = try_as<&AuxCall>(v.aux)
                        if ok {
                            if v.op == OP_STATIC_CALL and ac.fn == nil {
                                f.fatalf("value %v has *AuxCall with nil Fn", v)
                            }
                        } else {
                            f.fatalf("value %v has Aux type %T, want *AuxCall", v, v.aux)
                        }
                    }
                    can_have_aux = true
                }
                AUX_NAME_OFFSET_INT8 => {
                    {
                        let (_, ok) = try_as<&AuxNameOffset>(v.aux)
                        if not ok {
                            f.fatalf("value %v has Aux type %T, want *AuxNameOffset", v, v.aux)
                        }
                    }
                    can_have_aux = true
                    can_have_aux_int = true
                }
                AUX_SYM | AUX_TYP => {
                    can_have_aux = true
                }
                AUX_SYM_OFF | AUX_SYM_VAL_AND_OFF | AUX_TYP_SIZE => {
                    can_have_aux_int = true
                    can_have_aux = true
                }
                AUX_C_COP => {
                    if opcode_table[v.aux_int as Op].name == "OpInvalid" {
                        f.fatalf("value %v has an AuxInt value that is not a valid opcode", v)
                    }
                    can_have_aux_int = true
                }
                AUX_S390_XCC_MASK => {
                    {
                        let (_, ok) = try_as<s390x::CCMask>(v.aux)
                        if not ok {
                            f.fatalf("bad type %T for S390XCCMask in %v", v.aux, v)
                        }
                    }
                    can_have_aux = true
                }
                AUX_S390_X_ROTATE_PARAMS => {
                    {
                        let (_, ok) = try_as<s390x::RotateParams>(v.aux)
                        if not ok {
                            f.fatalf("bad type %T for S390XRotateParams in %v", v.aux, v)
                        }
                    }
                    can_have_aux = true
                }
                AUX_FLAG_CONSTANT => {
                    if v.aux_int < 0 or v.aux_int > 15 {
                        f.fatalf("bad FlagConstant AuxInt value for %v", v)
                    }
                    can_have_aux_int = true
                }
                AUX_PANIC_BOUNDS_C | AUX_PANIC_BOUNDS_CC => {
                    can_have_aux = true
                    can_have_aux_int = true
                }
                AUX_SIZE_AND_ALIGN => {
                    {
                        let (_, ok) = try_as<Int64Aux>(v.aux)
                        if not ok {
                            f.fatalf("value %v has Aux type %T, want int64Aux", v, v.aux)
                        }
                    }
                    can_have_aux = true
                    can_have_aux_int = true
                }
                _ => {
                    f.fatalf("unknown aux type %T for %s", opcode_table[v.op].aux_type, v.op)
                }
            }
            if not can_have_aux and v.aux != nil {
                f.fatalf("value %s has an Aux value %v but shouldn't", v.long_string(), v.aux)
            }
            if not can_have_aux_int and v.aux_int != 0 {
                f.fatalf("value %s has an AuxInt value %d but shouldn't", v.long_string(), v.aux_int)
            }
            for (i, arg) in v.args {
                if arg == nil {
                    f.fatalf("value %s has nil arg", v.long_string())
                }
                if v.op != OP_PHI {
                    if arg.type.is_memory() and i != v.args.length() - 1 {
                        f.fatalf("value %s has non-final memory arg (%d < %d)", v.long_string(), i, v.args.length() - 1)
                    }
                }
            }
            if value_mark[v.id] {
                f.fatalf("value %s appears twice!", v.long_string())
            }
            value_mark[v.id] = true
            if v.block != b {
                f.fatalf("%s.block != %s", v, b)
            }
            if v.op == OP_PHI and v.args.length() != b.preds.length() {
                f.fatalf("phi length %s does not match pred length %d for block %s", v.long_string(), b.preds.length(), b)
            }
            if v.op == OP_ADDR {
                if v.args.length() == 0 {
                    f.fatalf("no args for OpAddr %s", v.long_string())
                }
                if v.args[0].op != OP_SB {
                    f.fatalf("bad arg to OpAddr %v", v)
                }
            }
            if v.op == OP_LOCAL_ADDR {
                if v.args.length() != 2 {
                    f.fatalf("wrong # of args for OpLocalAddr %s", v.long_string())
                }
                if v.args[0].op != OP_SP {
                    f.fatalf("bad arg 0 to OpLocalAddr %v", v)
                }
                if not v.args[1].type.is_memory() {
                    f.fatalf("bad arg 1 to OpLocalAddr %v", v)
                }
            }
            if (v.op == OP_STRUCT_MAKE or v.op == OP_ARRAY_MAKE1) and v.type.size() == 0 {
                f.fatalf("zero-sized Make; use Empty instead %v", v)
            }
            if f.reg_alloc != nil and f.config.soft_float and v.type.is_float() {
                f.fatalf("unexpected floating-point type %v", v.long_string())
            }
            {
                let c = f.config
                when v.op is {
                    OP_SP | OP_SB => {
                        if v.type != c.types.uintptr {
                            f.fatalf("bad %s type: want uintptr, have %s", v.op, v.type.string())
                        }
                    }
                    OP_STRING_LEN => {
                        if v.type != c.types.int {
                            f.fatalf("bad %s type: want int, have %s", v.op, v.type.string())
                        }
                    }
                    OP_LOAD => {
                        if not v.args[1].type.is_memory() {
                            f.fatalf("bad arg 1 type to %s: want mem, have %s", v.op, v.args[1].type.string())
                        }
                    }
                    OP_STORE => {
                        if not v.type.is_memory() {
                            f.fatalf("bad %s type: want mem, have %s", v.op, v.type.string())
                        }
                        if not v.args[2].type.is_memory() {
                            f.fatalf("bad arg 2 type to %s: want mem, have %s", v.op, v.args[2].type.string())
                        }
                    }
                    OP_COND_SELECT => {
                        if not v.args[2].type.is_boolean() {
                            f.fatalf("bad arg 2 type to %s: want boolean, have %s", v.op, v.args[2].type.string())
                        }
                    }
                    OP_ADD_PTR => {
                        if not v.args[0].type.is_ptr_shaped() and v.args[0].type != c.types.uintptr {
                            f.fatalf("bad arg 0 type to %s: want ptr, have %s", v.op, v.args[0].long_string())
                        }
                        if not v.args[1].type.is_integer() {
                            f.fatalf("bad arg 1 type to %s: want integer, have %s", v.op, v.args[1].long_string())
                        }
                    }
                    OP_VAR_DEF => {
                        let mutable n = assert_as<&ir::Name>(v.aux)
                        if not n.type().has_pointers() and not is_merge_candidate(n) {
                            f.fatalf("vardef must be merge candidate or have pointer type %s", (assert_as<&ir::Name>(v.aux)).type().string())
                        }
                    }
                    OP_NIL_CHECK => {
                        if f.scheduled {
                            if v.uses != 0 {
                                f.fatalf("nilcheck must have 0 uses %s", v.uses)
                            }
                            if not v.type.is_void() {
                                f.fatalf("nilcheck must have void type %s", v.type.string())
                            }
                        } else {
                            if not v.type.is_ptr_shaped() and not v.type.is_uintptr() {
                                f.fatalf("nilcheck must have pointer type %s", v.type.string())
                            }
                        }
                        if not v.args[0].type.is_ptr_shaped() and not v.args[0].type.is_uintptr() {
                            f.fatalf("nilcheck must have argument of pointer type %s", v.args[0].type.string())
                        }
                        if not v.args[1].type.is_memory() {
                            f.fatalf("bad arg 1 type to %s: want mem, have %s", v.op, v.args[1].type.string())
                        }
                    }
                }
            }
            let mutable arg_size: int64 = 0
            when v.op is {
                OP_ADD8 | OP_SUB8 | OP_MUL8 | OP_DIV8 | OP_DIV8U | OP_MOD8 | OP_MOD8U | OP_AND8 | OP_OR8 | OP_XOR8 | OP_EQ8 | OP_NEQ8 | OP_LESS8 | OP_LEQ8 | OP_NEG8 | OP_COM8 | OP_SIGN_EXT8TO16 | OP_SIGN_EXT8TO32 | OP_SIGN_EXT8TO64 | OP_ZERO_EXT8TO16 | OP_ZERO_EXT8TO32 | OP_ZERO_EXT8TO64 => {
                    arg_size = 1
                }
                OP_ADD16 | OP_SUB16 | OP_MUL16 | OP_DIV16 | OP_DIV16U | OP_MOD16 | OP_MOD16U | OP_AND16 | OP_OR16 | OP_XOR16 | OP_EQ16 | OP_NEQ16 | OP_LESS16 | OP_LEQ16 | OP_NEG16 | OP_COM16 | OP_SIGN_EXT16TO32 | OP_SIGN_EXT16TO64 | OP_ZERO_EXT16TO32 | OP_ZERO_EXT16TO64 | OP_TRUNC16TO8 => {
                    arg_size = 2
                }
                OP_ADD32 | OP_SUB32 | OP_MUL32 | OP_DIV32 | OP_DIV32U | OP_MOD32 | OP_MOD32U | OP_AND32 | OP_OR32 | OP_XOR32 | OP_EQ32 | OP_NEQ32 | OP_LESS32 | OP_LEQ32 | OP_NEG32 | OP_COM32 | OP_SIGN_EXT32TO64 | OP_ZERO_EXT32TO64 | OP_TRUNC32TO8 | OP_TRUNC32TO16 => {
                    arg_size = 4
                }
                OP_ADD64 | OP_SUB64 | OP_MUL64 | OP_DIV64 | OP_DIV64U | OP_MOD64 | OP_MOD64U | OP_AND64 | OP_OR64 | OP_XOR64 | OP_EQ64 | OP_NEQ64 | OP_LESS64 | OP_LEQ64 | OP_NEG64 | OP_COM64 | OP_TRUNC64TO8 | OP_TRUNC64TO16 | OP_TRUNC64TO32 => {
                    arg_size = 8
                }
            }
            if arg_size != 0 {
                for (i, arg) in v.args {
                    if arg.type.size() != arg_size {
                        f.fatalf("arg %d to %s (%v) should be %d bytes in size, it is %s", i, v.op, v, arg_size, arg.type.string())
                    }
                }
            }
        }
    }
    if not block_mark[f.entry.id] {
        f.fatalf("entry block %v is missing", f.entry)
    }
    for b in f.blocks {
        for c in b.preds {
            if not block_mark[c.b.id] {
                f.fatalf("predecessor block %v for %v is missing", c, b)
            }
        }
        for c in b.succs {
            if not block_mark[c.b.id] {
                f.fatalf("successor block %v for %v is missing", c, b)
            }
        }
    }
    if f.entry.preds.length() > 0 {
        f.fatalf("entry block %s of %s has predecessor(s) %v", f.entry, f.name, f.entry.preds)
    }
    for b in f.blocks {
        for v in b.values {
            for (i, a) in v.args {
                if not value_mark[a.id] {
                    f.fatalf("%v, arg %d of %s, is missing", a, i, v.long_string())
                }
            }
        }
        for c in b.control_values() {
            if not value_mark[c.id] {
                f.fatalf("control value for %s is missing: %v", b, c)
            }
        }
    }
    {
        let mutable b = f.free_blocks
        while b != nil {
            if block_mark[b.id] {
                f.fatalf("used block b%d in free list", b.id)
            }
            b = b.succstorage[0].b
        }
    }
    {
        let mutable v = f.free_values
        while v != nil {
            if value_mark[v.id] {
                f.fatalf("used value v%d in free list", v.id)
            }
            v = v.argstorage[0]
        }
    }
    if f.reg_alloc == nil {
        let sdom = f.sdom()
        for b in f.blocks {
            for v in b.values {
                for (i, arg) in v.args {
                    let x = arg.block
                    let mutable y = b
                    if v.op == OP_PHI {
                        y = b.preds[i].b
                    }
                    if not dom_check(f, sdom, x, y) {
                        f.fatalf("arg %d of value %s does not dominate, arg=%s", i, v.long_string(), arg.long_string())
                    }
                }
            }
            for c in b.control_values() {
                if not dom_check(f, sdom, c.block, b) {
                    f.fatalf("control value %s for %s doesn't dominate", c, b)
                }
            }
        }
    }
    if f.reg_alloc == nil and f.pass != nil {
        let mutable ln = f.loopnest()
        if not ln.has_irreducible {
            let po = f.postorder_inner()
            for b in po {
                for s in b.succs {
                    let mutable bb = s.block()
                    if ln.b2l[b.id] == nil and ln.b2l[bb.id] != nil and bb != ln.b2l[bb.id].header {
                        f.fatalf("block %s not in loop branches to non-header block %s in loop", b.string(), bb.string())
                    }
                    if ln.b2l[b.id] != nil and ln.b2l[bb.id] != nil and bb != ln.b2l[bb.id].header and not ln.b2l[b.id].is_within_or_eq(ln.b2l[bb.id]) {
                        f.fatalf("block %s in loop branches to non-header block %s in non-containing loop", b.string(), bb.string())
                    }
                }
            }
        }
    }
    let mutable uses = ([int32])::with_length(f.num_values())
    for b in f.blocks {
        for v in b.values {
            for a in v.args {
                uses[a.id] += 1
            }
        }
        for c in b.control_values() {
            uses[c.id] += 1
        }
    }
    for b in f.blocks {
        for v in b.values {
            if v.uses != uses[v.id] {
                f.fatalf("%s has %d uses, but has Uses=%d", v, uses[v.id], v.uses)
            }
        }
    }
    mem_check(f)
}

//go:linkname mem_check cmd/compile/internal/ssa.memCheck
function mem_check(mutable f: &Func) {
    for b in f.blocks {
        for v in b.values {
            if v.type.is_tuple() and v.type.field_type(0).is_memory() {
                f.fatalf("memory is first in a tuple: %s\n", v.long_string())
            }
        }
    }
    for b in f.blocks {
        for v in b.values {
            if (v.op == OP_COPY or v.uses == 0) and v.type.is_memory() {
                return
            }
        }
        if b != f.entry and b.preds.length() == 0 {
            return
        }
    }
    let mutable lastmem = ([&Value])::with_length(f.num_blocks())
    let mutable ss = new_sparse_set(f.num_values())
    for b in f.blocks {
        ss.clear()
        for v in b.values {
            if v.op == OP_PHI or not v.type.is_memory() {
                continue
            }
            {
                let m = v.memory_arg()
                if m != nil {
                    ss.add(m.id)
                }
            }
        }
        for v in b.values {
            if not v.type.is_memory() {
                continue
            }
            if ss.contains(v.id) {
                continue
            }
            if lastmem[b.id] != nil {
                f.fatalf("two live memory values in %s: %s and %s", b, lastmem[b.id], v)
            }
            lastmem[b.id] = v
        }
        if lastmem[b.id] == nil {
            for v in b.values {
                if v.op == OP_PHI {
                    continue
                }
                let m = v.memory_arg()
                if m == nil {
                    continue
                }
                if lastmem[b.id] != nil and lastmem[b.id] != m {
                    f.fatalf("two live memory values in %s: %s and %s", b, lastmem[b.id], m)
                }
                lastmem[b.id] = m
            }
        }
    }
    loop {
        let mutable changed = false
        for b in f.blocks {
            if lastmem[b.id] != nil {
                continue
            }
            for e in b.preds {
                let p = e.b
                if lastmem[p.id] != nil {
                    lastmem[b.id] = lastmem[p.id]
                    changed = true
                    break
                }
            }
        }
        if not changed {
            break
        }
    }
    for b in f.blocks {
        for v in b.values {
            if v.op == OP_PHI and v.type.is_memory() {
                for (i, a) in v.args {
                    if a != lastmem[b.preds[i].b.id] {
                        f.fatalf("inconsistent memory phi %s %d %s %s", v.long_string(), i, a, lastmem[b.preds[i].b.id])
                    }
                }
            }
        }
    }
    if f.scheduled {
        for b in f.blocks {
            let mutable mem: &Value = nil
            for v in b.values {
                if v.op == OP_PHI {
                    if v.type.is_memory() {
                        mem = v
                    }
                    continue
                }
                if mem == nil and b.preds.length() > 0 {
                    mem = lastmem[b.preds[0].b.id]
                }
                for a in v.args {
                    if a.type.is_memory() and a != mem {
                        f.fatalf("two live mems @ %s: %s and %s", v, mem, a)
                    }
                }
                if v.type.is_memory() {
                    mem = v
                }
            }
        }
    }
    if f.scheduled {
        for b in f.blocks {
            let mutable seen_non_phi = false
            for v in b.values {
                when v.op is {
                    OP_PHI => {
                        if seen_non_phi {
                            f.fatalf("phi after non-phi @ %s: %s", b, v)
                        }
                    }
                    _ => {
                        seen_non_phi = true
                    }
                }
            }
        }
    }
}

//go:linkname dom_check cmd/compile/internal/ssa.domCheck
// dom_check reports whether x dominates y (including x==y).
function dom_check(f: &Func, sdom: SparseTree, x: &Block, y: &Block) -> boolean {
    if not sdom.is_ancestor_eq(f.entry, y) {
        return true
    }
    return sdom.is_ancestor_eq(x, y)
}

//go:linkname is_exact_float32 cmd/compile/internal/ssa.isExactFloat32
// is_exact_float32 reports whether x can be exactly represented as a float32.
function is_exact_float32(x: float) -> boolean {
    if bits::trailing_zeros64(math::float64bits(x)) < 52 - 23 {
        return false
    }
    return math::is_nan(x) or x == x as float32 as float
}
