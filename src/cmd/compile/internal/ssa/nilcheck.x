// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/nilcheck.go
module ssa

import cmd.compile.internal.ir
import cmd.internal.src
import internal.buildcfg
import unsafe as _

// nilcheckelim eliminates unnecessary nil checks.
// runs on machine-independent code.
function nilcheckelim(mutable f: &Func) {
    let sdom = f.sdom()
    type WalkState = integer
    const WORK: WalkState = 0
    const CLEAR_PTR: WalkState = 1
    struct Bp {
        block: &Block,
        ptr: &Value,
        op: WalkState,
    }
    let mutable work = ([Bp])::with_capacity(256)
    work = work.appending(Bp { block: f.entry })
    let mutable non_nil_values = f.cache.alloc_value_slice(f.num_values())
    defer f.cache.free_value_slice(non_nil_values)
    for b in f.blocks {
        for v in b.values {
            if v.op == OP_ADDR or v.op == OP_LOCAL_ADDR or v.op == OP_ADD_PTR or v.op == OP_OFF_PTR or v.op == OP_ADD32 or v.op == OP_ADD64 or v.op == OP_SUB32 or v.op == OP_SUB64 or v.op == OP_SLICE_PTR {
                non_nil_values[v.id] = v
            }
        }
    }
    {
        let mutable changed = true
        while changed {
            changed = false
            for b in f.blocks {
                for v in b.values {
                    if v.op == OP_PHI {
                        let mutable args_non_nil = true
                        for a in v.args {
                            if non_nil_values[a.id] == nil {
                                args_non_nil = false
                                break
                            }
                        }
                        if args_non_nil {
                            if non_nil_values[v.id] == nil {
                                changed = true
                            }
                            non_nil_values[v.id] = v
                        }
                    }
                }
            }
        }
    }
    let sset = f.new_sparse_set(f.num_values())
    defer f.ret_sparse_set(sset)
    let store_number = f.cache.alloc_int32_slice(f.num_values())
    defer f.cache.free_int32_slice(store_number)
    while work.length() > 0 {
        let node = work[work.length() - 1]
        work = work[..<work.length() - 1]
        when node.op is {
            WORK => {
                let mutable b = node.block
                if b.preds.length() == 1 {
                    let p = b.preds[0].b
                    if p.kind == BLOCK_IF and p.controls[0].op == OP_IS_NON_NIL and p.succs[0].b == b {
                        {
                            let ptr = p.controls[0].args[0]
                            if non_nil_values[ptr.id] == nil {
                                non_nil_values[ptr.id] = ptr
                                work = work.appending(Bp { op: CLEAR_PTR, ptr: ptr })
                            }
                        }
                    }
                }
                b.values = store_order(b.values, sset, store_number)
                let mutable pending_lines = f.cached_line_starts
                pending_lines.clear()
                for v in b.values {
                    when v.op is {
                        OP_IS_NON_NIL => {
                            let ptr = v.args[0]
                            if non_nil_values[ptr.id] != nil {
                                if v.pos.is_stmt() == src::POS_IS_STMT {
                                    pending_lines.add(v.pos)
                                    v.pos = v.pos.with_not_stmt()
                                }
                                v.reset(OP_CONST_BOOL)
                                v.aux_int = 1
                            }
                        }
                        OP_NIL_CHECK => {
                            let ptr = v.args[0]
                            {
                                let nil_check = non_nil_values[ptr.id]
                                if nil_check != nil {
                                    if f.fe.debug_checknil() and v.pos.line() > 1 {
                                        f.warnl(v.pos, "removed nil check")
                                    }
                                    if v.pos.is_stmt() == src::POS_IS_STMT {
                                        pending_lines.add(v.pos)
                                    }
                                    v.op = OP_COPY
                                    v.set_args1(nil_check)
                                    continue
                                }
                            }
                            non_nil_values[ptr.id] = v
                            work = work.appending(Bp { op: CLEAR_PTR, ptr: ptr })
                            {
                                if v.pos.is_stmt() != src::POS_NOT_STMT and not is_poor_statement_op(v.op) and pending_lines.contains(v.pos) {
                                    v.pos = v.pos.with_is_stmt()
                                    pending_lines.remove(v.pos)
                                }
                            }
                        }
                        _ => {
                            if v.pos.is_stmt() != src::POS_NOT_STMT and not is_poor_statement_op(v.op) and pending_lines.contains(v.pos) {
                                v.pos = v.pos.with_is_stmt()
                                pending_lines.remove(v.pos)
                            }
                        }
                    }
                }
                for j in 0..<b.values.length() {
                    let mutable v = b.values[j]
                    if v.pos.is_stmt() != src::POS_NOT_STMT and not is_poor_statement_op(v.op) and pending_lines.contains(v.pos) {
                        v.pos = v.pos.with_is_stmt()
                        pending_lines.remove(v.pos)
                    }
                }
                if pending_lines.contains(b.pos) {
                    b.pos = b.pos.with_is_stmt()
                    pending_lines.remove(b.pos)
                }
                {
                    let mutable w = sdom[node.block.id].child
                    while w != nil {
                        work = work.appending(Bp { op: WORK, block: w })
                        w = sdom[w.id].sibling
                    }
                }
            }
            CLEAR_PTR => {
                non_nil_values[node.ptr.id] = nil
                continue
            }
        }
    }
}

// All platforms are guaranteed to fault if we load/store to anything smaller than this address.
// This should agree with minLegalPointer in the runtime.
const MIN_ZERO_PAGE = 4096

//go:linkname fault_on_load cmd/compile/internal/ssa.faultOnLoad
// fault_on_load is true if a load to an address below minZeroPage will trigger a SIGSEGV.
let fault_on_load = buildcfg::goos != "aix"

// nilcheckelim2 eliminates unnecessary nil checks.
// Runs after lowering and scheduling.
function nilcheckelim2(mutable f: &Func) {
    let mutable unnecessary = f.new_sparse_map(f.num_values())
    defer f.ret_sparse_map(unnecessary)
    let mutable pending_lines = f.cached_line_starts
    for b in f.blocks {
        unnecessary.clear()
        pending_lines.clear()
        let mutable first_to_remove = b.values.length()
        {
            let mutable i = b.values.length() - 1
            while i >= 0 {
                let mutable v = b.values[i]
                if opcode_table[v.op].nil_check and unnecessary.contains(v.args[0].id) {
                    if f.fe.debug_checknil() and v.pos.line() > 1 {
                        f.warnl(v.pos, "removed nil check")
                    }
                    let (uid, _) = unnecessary.get(v.args[0].id)
                    let mutable u = b.values[uid]
                    if not u.pos.same_file_and_line(v.pos) {
                        if u.pos.is_stmt() == src::POS_IS_STMT {
                            pending_lines.add(u.pos)
                        }
                        u.pos = v.pos
                    } else if v.pos.is_stmt() == src::POS_IS_STMT {
                        pending_lines.add(v.pos)
                    }
                    v.reset(OP_UNKNOWN)
                    first_to_remove = i
                    i -= 1
                    continue
                }
                if v.type.is_memory() or (v.type.is_tuple() and v.type.field_type(1).is_memory()) {
                    if v.op == OP_VAR_LIVE or (v.op == OP_VAR_DEF and not (assert_as<&ir::Name>(v.aux)).type().has_pointers()) {
                        i -= 1
                        continue
                    }
                    unnecessary.clear()
                }
                let ptrstore: [&Value; 2] = ([&Value; 2])::zero()
                let mutable ptrs = ptrstore[..<0]
                if opcode_table[v.op].fault_on_nil_arg0 and (fault_on_load or v.type.is_memory()) {
                    ptrs = ptrs.appending(v.args[0])
                }
                if opcode_table[v.op].fault_on_nil_arg1 and (fault_on_load or (v.type.is_memory() and v.op != OP_PPC64_LOWERED_MOVE)) {
                    ptrs = ptrs.appending(v.args[1])
                }
                for ptr in ptrs {
                    when opcode_table[v.op].aux_type is {
                        AUX_SYM => {
                            if v.aux != nil {
                                continue
                            }
                        }
                        AUX_SYM_OFF => {
                            if v.aux != nil or v.aux_int < 0 or v.aux_int >= MIN_ZERO_PAGE {
                                continue
                            }
                        }
                        AUX_SYM_VAL_AND_OFF => {
                            let off = (v.aux_int as ValAndOff).off()
                            if v.aux != nil or off < 0 or off >= MIN_ZERO_PAGE {
                                continue
                            }
                        }
                        AUX_INT32 => {
                        }
                        AUX_INT64 => {
                        }
                        AUX_NONE | AUX_SIZE_AND_ALIGN => {
                        }
                        _ => {
                            v.fatalf("can't handle aux %s (type %d) yet\n", v.aux_string(), opcode_table[v.op].aux_type as integer)
                        }
                    }
                    unnecessary.set(ptr.id, i as int32)
                }
                i -= 1
            }
        }
        let mutable i = first_to_remove
        {
            let mutable j = i
            while j < b.values.length() {
                let mutable v = b.values[j]
                if v.op != OP_UNKNOWN {
                    if not not_stmt_boundary(v.op) and pending_lines.contains(v.pos) {
                        v.pos = v.pos.with_is_stmt()
                        pending_lines.remove(v.pos)
                    }
                    b.values[i] = v
                    i += 1
                }
                j += 1
            }
        }
        if pending_lines.contains(b.pos) {
            b.pos = b.pos.with_is_stmt()
        }
        b.truncate_values(i)
    }
}
