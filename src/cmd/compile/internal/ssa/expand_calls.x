// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/cmd/compile/internal/ssa/expand_calls.x
module ssa

import cmd.compile.internal.abi
import cmd.compile.internal.base
import cmd.compile.internal.ir
import cmd.compile.internal.types
import cmd.internal.src
import fmt
import unsafe as _

//x:linkname post_expand_calls_decompose cmd/compile/internal/ssa.postExpandCallsDecompose
function post_expand_calls_decompose(f: &Func) {
    decompose_user(f)
    decompose_builtin(f)
}

//x:linkname expand_calls cmd/compile/internal/ssa.expandCalls
function expand_calls(mutable f: &Func) {
    let (sp, _) = f.sp_sb()
    let mutable x = &ExpandState {
        f: f,
        debug: f.pass.debug,
        reg_size: f.config.reg_size,
        sp: sp,
        typs: &f.config.types,
        wide_selects: ({&Value: &Value})::new(),
        common_args: ({SelKey: &Value})::new(),
        common_selectors: ({SelKey: &Value})::new(),
        mem_for_call: ({ID: &Value})::new(),
    }
    if f.config.big_endian {
        x.first_op = OP_INT64_HI
        x.second_op = OP_INT64_LO
        x.first_type = x.typs.int32
        x.second_type = x.typs.u_int32
    } else {
        x.first_op = OP_INT64_LO
        x.second_op = OP_INT64_HI
        x.first_type = x.typs.u_int32
        x.second_type = x.typs.int32
    }
    let mutable selects: [&Value] = nil
    let mutable calls: [&Value] = nil
    let mutable args: [&Value] = nil
    let mutable exit_blocks: [&Block] = nil
    let mutable m0: &Value = nil
    for b in f.blocks {
        for v in b.values {
            when v.op is {
                OP_INIT_MEM => {
                    m0 = v
                }
                OP_CLOSURE_LE_CALL | OP_INTER_LE_CALL | OP_STATIC_LE_CALL | OP_TAIL_LE_CALL | OP_TAIL_LE_CALL_INTER => {
                    calls = calls.appending(v)
                }
                OP_ARG => {
                    args = args.appending(v)
                }
                OP_STORE => {
                    {
                        let mutable a = v.args[1]
                        if a.op == OP_SELECT_N and not can_ssa(a.type) {
                            if a.uses > 1 {
                                panic(fmt::errorf("Saw double use of wide SelectN %s operand of Store %s", a.long_string(), v.long_string()))
                            }
                            x.wide_selects[a] = v
                        }
                    }
                }
                OP_SELECT_N => {
                    if v.type == types::type_mem {
                        let call = v.args[0]
                        let mutable aux = assert_as<&AuxCall>(call.aux)
                        let mem = x.mem_for_call[call.id]
                        if mem == nil {
                            v.aux_int = aux.abi_info_field.out_registers_used() as int64
                            x.mem_for_call[call.id] = v
                        } else {
                            panic(fmt::errorf("Saw two memories for call %v, %v and %v", call, mem, v))
                        }
                    } else {
                        selects = selects.appending(v)
                    }
                }
                OP_SELECT_N_ADDR => {
                    let call = v.args[0]
                    let which = v.aux_int
                    let mutable aux = assert_as<&AuxCall>(call.aux)
                    let pt = v.type
                    let off = x.offset_from(x.f.entry, x.sp, aux.offset_of_result(which), pt)
                    v.copy_of(off)
                }
            }
        }
        if is_block_multi_value_exit(b) {
            exit_blocks = exit_blocks.appending(b)
        }
    }
    for v in args {
        let mutable rc = RegisterCursor {}
        let mutable a = x.pr_assign_for_arg(v)
        let aux = x.f.own_aux
        let regs = a.registers
        let mutable offset: int64 = 0
        if regs.length() == 0 {
            offset = a.frame_offset(aux.abi_info_field)
        }
        let aux_base = x.offset_from(x.f.entry, x.sp, offset, types::new_ptr(v.type))
        rc.init(regs, aux.abi_info_field, nil, aux_base, 0)
        x.rewrite_select_or_arg(f.entry.pos, f.entry, v, v, m0, v.type, rc)
    }
    for v in selects {
        if v.op == OP_INVALID {
            continue
        }
        let mutable call = v.args[0]
        let mutable aux = assert_as<&AuxCall>(call.aux)
        let mutable mem = x.mem_for_call[call.id]
        if mem == nil {
            mem = call.block.new_value1_i(call.pos, OP_SELECT_N, types::type_mem, aux.abi_info_field.out_registers_used() as int64, call)
            x.mem_for_call[call.id] = mem
        }
        let i = v.aux_int
        let regs = aux.regs_of_result(i)
        {
            let mutable store = x.wide_selects[v]
            if store != nil {
                let store_addr = store.args[0]
                let mutable mem = store.args[2]
                if regs.length() > 0 {
                    let mutable rc = RegisterCursor {}
                    rc.init(regs, aux.abi_info_field, nil, store_addr, 0)
                    mem = x.rewrite_wide_select_to_stores(call.pos, call.block, v, mem, v.type, rc)
                    store.copy_of(mem)
                } else {
                    let offset = aux.offset_of_result(i)
                    let aux_base = x.offset_from(x.f.entry, x.sp, offset, types::new_ptr(v.type))
                    let mutable move = store.block.new_value3_a(store.pos, OP_MOVE, types::type_mem, v.type, store_addr, aux_base, mem)
                    move.aux_int = v.type.size()
                    store.copy_of(move)
                }
                continue
            }
        }
        let mutable aux_base: &Value = nil
        if regs.length() == 0 {
            let offset = aux.offset_of_result(i)
            aux_base = x.offset_from(x.f.entry, x.sp, offset, types::new_ptr(v.type))
        }
        let mutable rc = RegisterCursor {}
        rc.init(regs, aux.abi_info_field, nil, aux_base, 0)
        x.rewrite_select_or_arg(call.pos, call.block, v, v, mem, v.type, rc)
    }
    let rewrite_call = function(mutable v: &Value, new_op: Op, arg_start: integer) {
        x.rewrite_call_args(v, arg_start)
        v.op = new_op
        let rts = abi::register_types((assert_as<&AuxCall>(v.aux)).abi_info_field.out_params())
        v.type = types::new_results(rts.appending(types::type_mem))
    }
    for v in calls {
        when v.op is {
            OP_STATIC_LE_CALL => {
                rewrite_call(v, OP_STATIC_CALL, 0)
            }
            OP_TAIL_LE_CALL => {
                rewrite_call(v, OP_TAIL_CALL, 0)
            }
            OP_TAIL_LE_CALL_INTER => {
                rewrite_call(v, OP_TAIL_CALL_INTER, 1)
            }
            OP_CLOSURE_LE_CALL => {
                rewrite_call(v, OP_CLOSURE_CALL, 2)
            }
            OP_INTER_LE_CALL => {
                rewrite_call(v, OP_INTER_CALL, 1)
            }
        }
    }
    for b in exit_blocks {
        let v = b.controls[0]
        x.rewrite_func_results(v, b, f.own_aux)
        b.set_control(v)
    }
}

function (mutable x: &ExpandState).rewrite_func_results(mutable v: &Value, mutable b: &Block, mutable aux: &AuxCall) {
    let m0 = v.memory_arg()
    let mutable mem = m0
    let mutable all_results = ([&Value])::with_length(0)
    let mutable old_args: [&Value] = nil
    let args_without_mem = v.args[..<v.args.length() - 1]
    for (j, a) in args_without_mem {
        old_args = old_args.appending(a)
        let i = j as int64
        let aux_type = aux.type_of_result(i)
        let aux_base = b.new_value2_a(v.pos, OP_LOCAL_ADDR, types::new_ptr(aux_type), aux.name_of_result(i), x.sp, mem)
        let aux_offset = 0 as int64
        let a_regs = aux.regs_of_result(j as int64)
        if a.op == OP_DEREFERENCE {
            a.op = OP_LOAD
        }
        let mutable rc = RegisterCursor {}
        let mutable result: &[&Value] = nil
        if a_regs.length() > 0 {
            result = &all_results
        } else {
            if a.op == OP_LOAD and a.args[0].op == OP_LOCAL_ADDR and a.args[0].aux == aux.name_of_result(i) {
                continue
            }
        }
        rc.init(a_regs, aux.abi_info_field, result, aux_base, aux_offset)
        mem = x.decompose_as_necessary(v.pos, b, a, mem, rc)
    }
    v.reset_args()
    v.add_args(all_results...)
    v.add_arg(mem)
    for a in old_args {
        if a.uses == 0 {
            if x.debug > 1 {
                x.printf("...marking %v unused\n", a.long_string())
            }
            x.invalidate_recursively(a)
        }
    }
    v.type = types::new_results(abi::register_types(aux.abi_info_field.out_params()).appending(types::type_mem))
    return
}

function (mutable x: &ExpandState).rewrite_call_args(mutable v: &Value, first_arg: integer) {
    if x.debug > 1 {
        x.indent(3)
        defer x.indent(-3)
        x.printf("rewriteCallArgs(%s; %d)\n", v.long_string(), first_arg)
    }
    let mutable aux = assert_as<&AuxCall>(v.aux)
    let m0 = v.memory_arg()
    let mutable mem = m0
    let mutable all_results = ([&Value])::with_length(0)
    let mutable old_args = ([&Value])::with_length(0)
    let args_without_mem = v.args[first_arg..<v.args.length() - 1]
    let mutable sp = x.sp
    if v.op == OP_TAIL_LE_CALL or v.op == OP_TAIL_LE_CALL_INTER {
        sp = v.block.new_value1(src::no_x_pos, OP_GET_CALLER_SP, x.typs.uintptr, mem)
    }
    for (i, a) in args_without_mem {
        old_args = old_args.appending(a)
        let aux_i = i as int64
        let a_regs = aux.regs_of_arg(aux_i)
        let a_type = aux.type_of_arg(aux_i)
        if a.op == OP_DEREFERENCE {
            a.op = OP_LOAD
        }
        let mutable rc = RegisterCursor {}
        let mutable result: &[&Value] = nil
        let mutable a_offset: int64 = 0
        if a_regs.length() > 0 {
            result = &all_results
        } else {
            a_offset = aux.offset_of_arg(aux_i)
        }
        if v.op == OP_TAIL_LE_CALL and a.op == OP_ARG and a.aux_int == 0 {
            let mutable n = assert_as<&ir::Name>(a.aux)
            if n.class == ir::PPARAM and n.frame_offset() + x.f.config.ctxt_field.arch.arch.fixed_frame_size == a_offset {
                continue
            }
        }
        if x.debug > 1 {
            x.printf("...storeArg %s, %v, %d\n", a.long_string(), a_type, a_offset)
        }
        rc.init(a_regs, aux.abi_info_field, result, sp, a_offset)
        mem = x.decompose_as_necessary(v.pos, v.block, a, mem, rc)
    }
    let pre_arg_store: [&Value; 2] = ([&Value; 2])::zero()
    let pre_args = pre_arg_store[..<0].extend(v.args[0..<first_arg])
    v.reset_args()
    v.add_args(pre_args...)
    v.add_args(all_results...)
    v.add_arg(mem)
    for a in old_args {
        if a.uses == 0 {
            x.invalidate_recursively(a)
        }
    }
    return
}

function (mutable x: &ExpandState).decompose_pair(mutable pos: src::XPos, mutable b: &Block, a: &Value, mutable mem: &Value, t0: &types::Type, t1: &types::Type, o0: Op, o1: Op, mutable rc: &RegisterCursor) -> &Value {
    let mutable e = b.new_value1(pos, o0, t0, a)
    pos = pos.with_not_stmt()
    mem = x.decompose_as_necessary(pos, b, e, mem, rc.next(t0))
    e = b.new_value1(pos, o1, t1, a)
    mem = x.decompose_as_necessary(pos, b, e, mem, rc.next(t1))
    return mem
}

function (mutable x: &ExpandState).decompose_one(mutable pos: src::XPos, mutable b: &Block, a: &Value, mutable mem: &Value, t0: &types::Type, o0: Op, mutable rc: &RegisterCursor) -> &Value {
    let e = b.new_value1(pos, o0, t0, a)
    pos = pos.with_not_stmt()
    mem = x.decompose_as_necessary(pos, b, e, mem, rc.next(t0))
    return mem
}

// ExpandState.decompose_as_necessary converts a value (perhaps an aggregate) passed to a call or returned by a function,
// into the appropriate sequence of stores and register assignments to transmit that value in a given ABI, and
// returns the current memory after this convert/rewrite (it may be the input memory, perhaps stores were needed.)
// 'pos' is the source position all this is tied to
// 'b' is the enclosing block
// 'a' is the value to decompose
// 'm0' is the input memory arg used for the first store (or returned if there are no stores)
// 'rc' is a registerCursor which identifies the register/memory destination for the value
function (mutable x: &ExpandState).decompose_as_necessary(mutable pos: src::XPos, mutable b: &Block, mutable a: &Value, mutable m0: &Value, mutable rc: RegisterCursor) -> &Value {
    if x.debug > 1 {
        x.indent(3)
        defer x.indent(-3)
    }
    let mutable at = a.type
    if at.size() == 0 {
        return m0
    }
    if a.op == OP_DEREFERENCE {
        a.op = OP_LOAD
    }
    if not rc.has_regs() and not can_ssa(at) {
        let mutable dst = x.offset_from(b, rc.store_dest, rc.store_offset, types::new_ptr(at))
        if x.debug > 1 {
            x.printf("...recur store %s at %s\n", a.long_string(), dst.long_string())
        }
        if a.op == OP_LOAD {
            m0 = b.new_value3_a(pos, OP_MOVE, types::type_mem, at, dst, a.args[0], m0)
            m0.aux_int = at.size()
            return m0
        } else {
            panic(fmt::errorf("Store of not a load"))
        }
    }
    let mutable mem = m0
    when at.kind() is {
        types::TARRAY => {
            let et = at.elem()
            {
                let mutable i = 0 as int64
                while i < at.num_elem() {
                    let e = b.new_value1_i(pos, OP_ARRAY_SELECT, et, i, a)
                    pos = pos.with_not_stmt()
                    mem = x.decompose_as_necessary(pos, b, e, mem, rc.next(et))
                    i += 1
                }
            }
            return mem
        }
        types::TSTRUCT => {
            if at.is_simd() {
                break
            }
            {
                let mutable i = 0
                while i < at.num_fields() {
                    let et = at.field(i).type
                    let mutable e = b.new_value1_i(pos, OP_STRUCT_SELECT, et, i as int64, a)
                    pos = pos.with_not_stmt()
                    if x.debug > 1 {
                        x.printf("...recur decompose %s, %v\n", e.long_string(), et)
                    }
                    mem = x.decompose_as_necessary(pos, b, e, mem, rc.next(et))
                    i += 1
                }
            }
            return mem
        }
        types::TSLICE => {
            mem = x.decompose_one(pos, b, a, mem, at.elem().ptr_to(), OP_SLICE_PTR, &rc)
            pos = pos.with_not_stmt()
            mem = x.decompose_one(pos, b, a, mem, x.typs.int, OP_SLICE_LEN, &rc)
            return x.decompose_one(pos, b, a, mem, x.typs.int, OP_SLICE_CAP, &rc)
        }
        types::TSTRING => {
            return x.decompose_pair(pos, b, a, mem, x.typs.byte_ptr, x.typs.int, OP_STRING_PTR, OP_STRING_LEN, &rc)
        }
        types::TINTER => {
            mem = x.decompose_one(pos, b, a, mem, x.typs.uintptr, OP_I_TAB, &rc)
            pos = pos.with_not_stmt()
            if a.op == OP_I_MAKE {
                let mutable data = a.args[1]
                while data.op == OP_STRUCT_MAKE or data.op == OP_ARRAY_MAKE1 {
                    for a in data.args {
                        if a.type.size() > 0 {
                            data = a
                            break
                        }
                    }
                }
                return x.decompose_as_necessary(pos, b, data, mem, rc.next(data.type))
            }
            return x.decompose_one(pos, b, a, mem, x.typs.byte_ptr, OP_I_DATA, &rc)
        }
        types::TCOMPLEX64 => {
            return x.decompose_pair(pos, b, a, mem, x.typs.float32, x.typs.float32, OP_COMPLEX_REAL, OP_COMPLEX_IMAG, &rc)
        }
        types::TCOMPLEX128 => {
            return x.decompose_pair(pos, b, a, mem, x.typs.float64, x.typs.float64, OP_COMPLEX_REAL, OP_COMPLEX_IMAG, &rc)
        }
        types::TINT64 => {
            if at.size() > x.reg_size {
                return x.decompose_pair(pos, b, a, mem, x.first_type, x.second_type, x.first_op, x.second_op, &rc)
            }
        }
        types::TUINT64 => {
            if at.size() > x.reg_size {
                return x.decompose_pair(pos, b, a, mem, x.typs.u_int32, x.typs.u_int32, x.first_op, x.second_op, &rc)
            }
        }
    }
    if rc.has_regs() {
        if x.debug > 1 {
            x.printf("...recur addArg %s\n", a.long_string())
        }
        rc.add_arg(a)
    } else {
        let mutable dst = x.offset_from(b, rc.store_dest, rc.store_offset, types::new_ptr(at))
        if x.debug > 1 {
            x.printf("...recur store %s at %s\n", a.long_string(), dst.long_string())
        }
        mem = b.new_value3_a(pos, OP_STORE, types::type_mem, at, dst, a, mem)
    }
    return mem
}

// Convert scalar OpArg into the proper OpWhateverArg instruction
// Convert scalar OpSelectN into perhaps-differently-indexed OpSelectN
// Convert aggregate OpArg into Make of its parts (which are eventually scalars)
// Convert aggregate OpSelectN into Make of its parts (which are eventually scalars)
// Returns the converted value.
// - "pos" the position for any generated instructions
// - "b" the block for any generated instructions
// - "container" the outermost OpArg/OpSelectN
// - "a" the instruction to overwrite, if any (only the outermost caller)
// - "m0" the memory arg for any loads that are necessary
// - "at" the type of the Arg/part
// - "rc" the register/memory cursor locating the various parts of the Arg.
function (mutable x: &ExpandState).rewrite_select_or_arg(mutable pos: src::XPos, mutable b: &Block, mutable container: &Value, mutable a: &Value, mutable m0: &Value, mutable at: &types::Type, mutable rc: RegisterCursor) -> &Value {
    if at == types::type_mem {
        a.copy_of(m0)
        return a
    }
    let make_of = function(mutable a: &Value, op: Op, args: [&Value]) -> &Value {
        if a == nil {
            a = b.new_value0(pos, op, at)
            a.add_args(args...)
        } else {
            a.reset_args()
            (a.aux, a.aux_int) = (nil, 0)
            (a.pos, a.op, a.type) = (pos, op, at)
            a.add_args(args...)
        }
        return a
    }
    if at.size() == 0 {
        return make_of(a, OP_EMPTY, nil)
    }
    let sk = SelKey { from: container, size: 0, offset_or_index: rc.store_offset, typ: at }
    let dupe = x.common_selectors[sk]
    if dupe != nil {
        if a == nil {
            return dupe
        }
        a.copy_of(dupe)
        return a
    }
    let arg_store: [&Value; 10] = ([&Value; 10])::zero()
    let mutable args = arg_store[..<0]
    let add_arg = function(a0: &Value) {
        if a0 == nil {
            let mutable as = "<nil>"
            if a != nil {
                as = a.long_string()
            }
            panic(fmt::errorf("a0 should not be nil, a=%v, container=%v, at=%v", as, container.long_string(), at))
        }
        args = args.appending(a0)
    }
    when at.kind() is {
        types::TARRAY => {
            let et = at.elem()
            {
                let mutable i = 0 as int64
                while i < at.num_elem() {
                    let e = x.rewrite_select_or_arg(pos, b, container, nil, m0, et, rc.next(et))
                    add_arg(e)
                    i += 1
                }
            }
            a = make_of(a, OP_ARRAY_MAKE1, args)
            x.common_selectors[sk] = a
            return a
        }
        types::TSTRUCT => {
            if at.is_simd() {
                break
            }
            {
                let mutable i = 0
                while i < at.num_fields() {
                    let mutable et = at.field(i).type
                    let e = x.rewrite_select_or_arg(pos, b, container, nil, m0, et, rc.next(et))
                    if e == nil {
                        panic(fmt::errorf("nil e, et=%v, et.Size()=%d, i=%d", et, et.size(), i))
                    }
                    add_arg(e)
                    pos = pos.with_not_stmt()
                    i += 1
                }
            }
            if at.num_fields() > MAX_STRUCT and not types::is_direct_iface(at) {
                panic(fmt::errorf("Too many fields (%d, %d bytes), container=%s", at.num_fields(), at.size(), container.long_string()))
            }
            a = make_of(a, OP_STRUCT_MAKE, args)
            x.common_selectors[sk] = a
            return a
        }
        types::TSLICE => {
            add_arg(x.rewrite_select_or_arg(pos, b, container, nil, m0, at.elem().ptr_to(), rc.next(x.typs.byte_ptr)))
            pos = pos.with_not_stmt()
            add_arg(x.rewrite_select_or_arg(pos, b, container, nil, m0, x.typs.int, rc.next(x.typs.int)))
            add_arg(x.rewrite_select_or_arg(pos, b, container, nil, m0, x.typs.int, rc.next(x.typs.int)))
            a = make_of(a, OP_SLICE_MAKE, args)
            x.common_selectors[sk] = a
            return a
        }
        types::TSTRING => {
            add_arg(x.rewrite_select_or_arg(pos, b, container, nil, m0, x.typs.byte_ptr, rc.next(x.typs.byte_ptr)))
            pos = pos.with_not_stmt()
            add_arg(x.rewrite_select_or_arg(pos, b, container, nil, m0, x.typs.int, rc.next(x.typs.int)))
            a = make_of(a, OP_STRING_MAKE, args)
            x.common_selectors[sk] = a
            return a
        }
        types::TINTER => {
            add_arg(x.rewrite_select_or_arg(pos, b, container, nil, m0, x.typs.uintptr, rc.next(x.typs.uintptr)))
            pos = pos.with_not_stmt()
            add_arg(x.rewrite_select_or_arg(pos, b, container, nil, m0, x.typs.byte_ptr, rc.next(x.typs.byte_ptr)))
            a = make_of(a, OP_I_MAKE, args)
            x.common_selectors[sk] = a
            return a
        }
        types::TCOMPLEX64 => {
            add_arg(x.rewrite_select_or_arg(pos, b, container, nil, m0, x.typs.float32, rc.next(x.typs.float32)))
            pos = pos.with_not_stmt()
            add_arg(x.rewrite_select_or_arg(pos, b, container, nil, m0, x.typs.float32, rc.next(x.typs.float32)))
            a = make_of(a, OP_COMPLEX_MAKE, args)
            x.common_selectors[sk] = a
            return a
        }
        types::TCOMPLEX128 => {
            add_arg(x.rewrite_select_or_arg(pos, b, container, nil, m0, x.typs.float64, rc.next(x.typs.float64)))
            pos = pos.with_not_stmt()
            add_arg(x.rewrite_select_or_arg(pos, b, container, nil, m0, x.typs.float64, rc.next(x.typs.float64)))
            a = make_of(a, OP_COMPLEX_MAKE, args)
            x.common_selectors[sk] = a
            return a
        }
        types::TINT64 => {
            if at.size() > x.reg_size {
                add_arg(x.rewrite_select_or_arg(pos, b, container, nil, m0, x.first_type, rc.next(x.first_type)))
                pos = pos.with_not_stmt()
                add_arg(x.rewrite_select_or_arg(pos, b, container, nil, m0, x.second_type, rc.next(x.second_type)))
                if not x.f.config.big_endian {
                    (args[0], args[1]) = (args[1], args[0])
                }
                a = make_of(a, OP_INT64_MAKE, args)
                x.common_selectors[sk] = a
                return a
            }
        }
        types::TUINT64 => {
            if at.size() > x.reg_size {
                add_arg(x.rewrite_select_or_arg(pos, b, container, nil, m0, x.typs.u_int32, rc.next(x.typs.u_int32)))
                pos = pos.with_not_stmt()
                add_arg(x.rewrite_select_or_arg(pos, b, container, nil, m0, x.typs.u_int32, rc.next(x.typs.u_int32)))
                if not x.f.config.big_endian {
                    (args[0], args[1]) = (args[1], args[0])
                }
                a = make_of(a, OP_INT64_MAKE, args)
                x.common_selectors[sk] = a
                return a
            }
        }
    }
    if container.op == OP_ARG {
        if rc.has_regs() {
            let (op, i) = rc.arg_op_and_register_for()
            let name = assert_as<&ir::Name>(container.aux)
            a = make_of(a, op, nil)
            a.aux_int = i
            a.aux = &AuxNameOffset { name: name, offset: rc.store_offset }
        } else {
            let key = SelKey { from: container, offset_or_index: rc.store_offset, size: at.size(), typ: at }
            let w = x.common_args[key]
            if w != nil and w.uses != 0 {
                if a == nil {
                    a = w
                } else {
                    a.copy_of(w)
                }
            } else {
                if a == nil {
                    let aux = container.aux
                    let aux_int = container.aux_int + rc.store_offset
                    a = container.block.new_value0_ia(container.pos, OP_ARG, at, aux_int, aux)
                }
                x.common_args[key] = a
            }
        }
    } else if container.op == OP_SELECT_N {
        let mutable call = container.args[0]
        let mutable aux = assert_as<&AuxCall>(call.aux)
        let which = container.aux_int
        if at == types::type_mem {
            if a != m0 or a != x.mem_for_call[call.id] {
                panic(fmt::errorf("Memories %s, %s, and %s should all be equal after %s", a.long_string(), m0.long_string(), x.mem_for_call[call.id], call.long_string()))
            }
        } else if rc.has_regs() {
            let mutable first_reg = 0 as uint32
            {
                let mutable i = 0
                while i < which as integer {
                    first_reg += aux.abi_info_field.out_param(i).registers.length() as uint32
                    i += 1
                }
            }
            let reg = (rc.next_slice + (first_reg as Abi1RO)) as int64
            a = make_of(a, OP_SELECT_N, [call])
            a.aux_int = reg
        } else {
            let off = x.offset_from(x.f.entry, x.sp, rc.store_offset + aux.offset_of_result(which), types::new_ptr(at))
            a = make_of(a, OP_LOAD, [off, m0])
        }
    } else {
        panic(fmt::errorf("Expected container OpArg or OpSelectN, saw %v instead", container.long_string()))
    }
    x.common_selectors[sk] = a
    return a
}

// ExpandState.rewrite_wide_select_to_stores handles the case of a SelectN'd result from a function call that is too large for SSA,
// but is transferred in registers.  In this case the register cursor tracks both operands; the register sources and
// the memory destinations.
// This returns the memory flowing out of the last store
function (mutable x: &ExpandState).rewrite_wide_select_to_stores(mutable pos: src::XPos, mutable b: &Block, mutable container: &Value, mutable m0: &Value, mutable at: &types::Type, mutable rc: RegisterCursor) -> &Value {
    if at.size() == 0 {
        return m0
    }
    when at.kind() is {
        types::TARRAY => {
            let et = at.elem()
            {
                let mutable i = 0 as int64
                while i < at.num_elem() {
                    m0 = x.rewrite_wide_select_to_stores(pos, b, container, m0, et, rc.next(et))
                    i += 1
                }
            }
            return m0
        }
        types::TSTRUCT => {
            if at.is_simd() {
                break
            }
            {
                let mutable i = 0
                while i < at.num_fields() {
                    let et = at.field(i).type
                    m0 = x.rewrite_wide_select_to_stores(pos, b, container, m0, et, rc.next(et))
                    pos = pos.with_not_stmt()
                    i += 1
                }
            }
            return m0
        }
        types::TSLICE => {
            m0 = x.rewrite_wide_select_to_stores(pos, b, container, m0, at.elem().ptr_to(), rc.next(x.typs.byte_ptr))
            pos = pos.with_not_stmt()
            m0 = x.rewrite_wide_select_to_stores(pos, b, container, m0, x.typs.int, rc.next(x.typs.int))
            m0 = x.rewrite_wide_select_to_stores(pos, b, container, m0, x.typs.int, rc.next(x.typs.int))
            return m0
        }
        types::TSTRING => {
            m0 = x.rewrite_wide_select_to_stores(pos, b, container, m0, x.typs.byte_ptr, rc.next(x.typs.byte_ptr))
            pos = pos.with_not_stmt()
            m0 = x.rewrite_wide_select_to_stores(pos, b, container, m0, x.typs.int, rc.next(x.typs.int))
            return m0
        }
        types::TINTER => {
            m0 = x.rewrite_wide_select_to_stores(pos, b, container, m0, x.typs.uintptr, rc.next(x.typs.uintptr))
            pos = pos.with_not_stmt()
            m0 = x.rewrite_wide_select_to_stores(pos, b, container, m0, x.typs.byte_ptr, rc.next(x.typs.byte_ptr))
            return m0
        }
        types::TCOMPLEX64 => {
            m0 = x.rewrite_wide_select_to_stores(pos, b, container, m0, x.typs.float32, rc.next(x.typs.float32))
            pos = pos.with_not_stmt()
            m0 = x.rewrite_wide_select_to_stores(pos, b, container, m0, x.typs.float32, rc.next(x.typs.float32))
            return m0
        }
        types::TCOMPLEX128 => {
            m0 = x.rewrite_wide_select_to_stores(pos, b, container, m0, x.typs.float64, rc.next(x.typs.float64))
            pos = pos.with_not_stmt()
            m0 = x.rewrite_wide_select_to_stores(pos, b, container, m0, x.typs.float64, rc.next(x.typs.float64))
            return m0
        }
        types::TINT64 => {
            if at.size() > x.reg_size {
                m0 = x.rewrite_wide_select_to_stores(pos, b, container, m0, x.first_type, rc.next(x.first_type))
                pos = pos.with_not_stmt()
                m0 = x.rewrite_wide_select_to_stores(pos, b, container, m0, x.second_type, rc.next(x.second_type))
                return m0
            }
        }
        types::TUINT64 => {
            if at.size() > x.reg_size {
                m0 = x.rewrite_wide_select_to_stores(pos, b, container, m0, x.typs.u_int32, rc.next(x.typs.u_int32))
                pos = pos.with_not_stmt()
                m0 = x.rewrite_wide_select_to_stores(pos, b, container, m0, x.typs.u_int32, rc.next(x.typs.u_int32))
                return m0
            }
        }
    }
    if container.op == OP_SELECT_N {
        let call = container.args[0]
        let mutable aux = assert_as<&AuxCall>(call.aux)
        let which = container.aux_int
        if rc.has_regs() {
            let mutable first_reg = 0 as uint32
            {
                let mutable i = 0
                while i < which as integer {
                    first_reg += aux.abi_info_field.out_param(i).registers.length() as uint32
                    i += 1
                }
            }
            let reg = (rc.next_slice + (first_reg as Abi1RO)) as int64
            let a = b.new_value1_i(pos, OP_SELECT_N, at, reg, call)
            let dst = x.offset_from(b, rc.store_dest, rc.store_offset, types::new_ptr(at))
            m0 = b.new_value3_a(pos, OP_STORE, types::type_mem, at, dst, a, m0)
        } else {
            panic(fmt::errorf("Expected rc to have registers"))
        }
    } else {
        panic(fmt::errorf("Expected container OpSelectN, saw %v instead", container.long_string()))
    }
    return m0
}

//x:linkname is_block_multi_value_exit cmd/compile/internal/ssa.isBlockMultiValueExit
function is_block_multi_value_exit(b: &Block) -> boolean {
    return (b.kind == BLOCK_RET or b.kind == BLOCK_RET_JMP) and b.controls[0] != nil and b.controls[0].op == OP_MAKE_RESULT
}

export type Abi1RO = uint8

// A registerCursor tracks which register is used for an Arg or regValues, or a piece of such.
struct RegisterCursor {
    store_dest: &Value,
    store_offset: int64,
    regs: [abi::RegIndex],
    next_slice: Abi1RO,
    config: &abi::ABIConfig,
    reg_values: &[&Value],
}

export function (mutable c: &RegisterCursor).string() -> string {
    let mutable dest = "<none>"
    if c.store_dest != nil {
        dest = fmt::sprintf("%s+%d", c.store_dest.string(), c.store_offset)
    }
    let mutable regs = "<none>"
    if c.reg_values != nil {
        regs = ""
        for (i, x) in *c.reg_values {
            if i > 0 {
                regs = regs + "; "
            }
            regs = regs + x.long_string()
        }
    }
    return fmt::sprintf("RCSR{storeDest=%v, regsLen=%d, nextSlice=%d, regValues=[%s]}", dest, c.regs.length(), c.next_slice, regs)
}

// RegisterCursor.next effectively post-increments the register cursor; the receiver is advanced,
// the (aligned) old value is returned.
function (mutable c: &RegisterCursor).next(mutable t: &types::Type) -> RegisterCursor {
    c.store_offset = types::round_up(c.store_offset, t.alignment())
    let rc = *c
    c.store_offset = types::round_up(c.store_offset + t.size(), t.alignment())
    if c.next_slice as integer < c.regs.length() {
        let w = c.config.num_param_regs(t)
        c.next_slice += w as Abi1RO
    }
    return rc
}

// RegisterCursor.plus returns a register cursor offset from the original, without modifying the original.
function (c: &RegisterCursor).plus(reg_width: Abi1RO) -> RegisterCursor {
    let mutable rc = *c
    rc.next_slice += reg_width
    return rc
}

function (mutable c: &RegisterCursor).init(regs: [abi::RegIndex], mutable info: &abi::ABIParamResultInfo, result: &[&Value], store_dest: &Value, store_offset: int64) {
    c.regs = regs
    c.next_slice = 0
    c.store_offset = store_offset
    c.store_dest = store_dest
    c.config = info.config()
    c.reg_values = result
}

function (mutable c: &RegisterCursor).add_arg(v: &Value) {
    *c.reg_values = (*c.reg_values).appending(v)
}

function (c: &RegisterCursor).has_regs() -> boolean {
    return c.regs.length() > 0
}

export function (c: &RegisterCursor).arg_op_and_register_for() -> (Op, int64) {
    let r = c.regs[c.next_slice]
    return arg_op_and_register_for(r, c.config)
}

//x:linkname arg_op_and_register_for cmd/compile/internal/ssa.ArgOpAndRegisterFor
// arg_op_and_register_for converts an abi register index into an ssa Op and corresponding
// arg register index.
export function arg_op_and_register_for(r: abi::RegIndex, mutable abi_config: &abi::ABIConfig) -> (Op, int64) {
    let i = abi_config.float_index_for(r)
    if i >= 0 {
        return (OP_ARG_FLOAT_REG, i)
    }
    return (OP_ARG_INT_REG, r as int64)
}

struct SelKey {
    from: &Value,
    offset_or_index: int64,
    size: int64,
    typ: &types::Type,
}

struct ExpandState {
    f: &Func,
    debug: integer,
    reg_size: int64,
    sp: &Value,
    typs: &Types,
    first_op: Op,
    second_op: Op,
    first_type: &types::Type,
    second_type: &types::Type,
    wide_selects: {&Value: &Value},
    common_selectors: {SelKey: &Value},
    common_args: {SelKey: &Value},
    mem_for_call: {ID: &Value},
    indent_level: integer,
}

// ExpandState.offset_from creates an offset from a pointer, simplifying chained offsets and offsets from SP
function (mutable x: &ExpandState).offset_from(mutable b: &Block, mutable from: &Value, mutable offset: int64, mutable pt: &types::Type) -> &Value {
    let mutable ft = from.type
    if offset == 0 {
        if ft == pt {
            return from
        }
        if (ft.is_ptr() or ft.is_unsafe_ptr()) and pt.is_ptr() {
            return from
        }
    }
    while from.op == OP_OFF_PTR {
        offset += from.aux_int
        from = from.args[0]
    }
    if from == x.sp {
        return x.f.const_off_ptr_sp(pt, offset, x.sp)
    }
    return b.new_value1_i(from.pos.with_not_stmt(), OP_OFF_PTR, pt, offset, from)
}

// ExpandState.pr_assign_for_arg returns the ABIParamAssignment for v, assumed to be an OpArg.
function (x: &ExpandState).pr_assign_for_arg(mutable v: &Value) -> &abi::ABIParamAssignment {
    if v.op != OP_ARG {
        panic(fmt::errorf("Wanted OpArg, instead saw %s", v.long_string()))
    }
    return param_assignment_for_arg_name(x.f, assert_as<&ir::Name>(v.aux))
}

//x:linkname param_assignment_for_arg_name cmd/compile/internal/ssa.ParamAssignmentForArgName
// param_assignment_for_arg_name returns the ABIParamAssignment for f's arg with matching name.
export function param_assignment_for_arg_name(f: &Func, name: &ir::Name) -> &abi::ABIParamAssignment {
    let mutable abi_info = f.own_aux.abi_info_field
    let mutable ip = abi_info.in_params()
    for (i, a) in ip {
        if a.name == name {
            return &ip[i]
        }
    }
    panic(fmt::errorf("Did not match param %v in prInfo %+v", name, abi_info.in_params()))
}

// ExpandState.indent increments (or decrements) the indentation.
function (mutable x: &ExpandState).indent(n: integer) {
    x.indent_level += n
}

// ExpandState.printf does an indented fmt.Printf on the format and args.
export function (x: &ExpandState).printf(format: string, a: [any]...) -> (integer, Error) {
    if x.indent_level > 0 {
        fmt::printf("%[1]*s", x.indent_level, "")
    }
    return fmt::printf(format, a...)
}

function (mutable x: &ExpandState).invalidate_recursively(mutable a: &Value) {
    let mutable s: string = ""
    if x.debug > 0 {
        let mutable plus = " "
        if a.pos.is_stmt() == src::POS_IS_STMT {
            plus = " +"
        }
        s = a.string() + plus + a.pos.line_number() + " " + a.long_string()
        if x.debug > 1 {
            x.printf("...marking %v unused\n", s)
        }
    }
    let lost = a.invalidate_recursively()
    if x.debug & 1 != 0 and lost {
        x.printf("Lost statement marker in %s on former %s\n", base::ctxt.pkgpath + "." + x.f.name, s)
    }
}
