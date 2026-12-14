// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/writebarrier.go
module ssa

import cmd.compile.internal.reflectdata
import cmd.compile.internal.types
import cmd.internal.obj
import cmd.internal.objabi
import cmd.internal.src
import fmt
import internal.buildcfg
import unsafe as _

// A ZeroRegion records parts of an object which are known to be zero.
// A ZeroRegion only applies to a single memory state.
// Each bit in mask is set if the corresponding pointer-sized word of
// the base object is known to be zero.
// In other words, if mask & (1<<i) != 0, then [base+i*ptrSize, base+(i+1)*ptrSize)
// is known to be zero.
export struct ZeroRegion {
    base: &Value,
    mask: uint64,
}

//go:linkname might_be_heap_pointer cmd/compile/internal/ssa.mightBeHeapPointer
// might_be_heap_pointer reports whether v might point to the heap.
// v must have pointer type.
function might_be_heap_pointer(v: &Value) -> boolean {
    if is_global_addr(v) {
        return false
    }
    return true
}

//go:linkname might_contain_heap_pointer cmd/compile/internal/ssa.mightContainHeapPointer
// might_contain_heap_pointer reports whether the data currently at addresses
// [ptr,ptr+size) might contain heap pointers. "currently" means at memory state mem.
// zeroes contains ZeroRegion data to help make that decision (see computeZeroMap).
function might_contain_heap_pointer(mutable ptr: &Value, size: int64, mem: &Value, zeroes: {ID: ZeroRegion}) -> boolean {
    if is_read_only_global_addr(ptr) {
        return false
    }
    let mutable off: int64 = 0
    while ptr.op == OP_OFF_PTR {
        off += ptr.aux_int
        ptr = ptr.args[0]
    }
    let ptr_size = ptr.block.func.config.ptr_size
    if off % ptr_size != 0 {
        return true
    }
    if size % ptr_size != 0 {
        ptr.fatalf("unaligned pointer write")
    }
    if off < 0 or off + size > 64 * ptr_size {
        return true
    }
    let z = zeroes[mem.id]
    if ptr != z.base {
        return true
    }
    let m = (((1 as uint64) << (size / ptr_size)) - 1) << (off / ptr_size)
    if z.mask & m == m {
        return false
    }
    return true
}

// needwb reports whether we need write barrier for store op v.
// v must be Store/Move/Zero.
// zeroes provides known zero information (keyed by ID of memory-type values).
function needwb(mutable v: &Value, zeroes: {ID: ZeroRegion}) -> boolean {
    let (mutable t, ok) = try_as<&types::Type>(v.aux)
    if not ok {
        v.fatalf("store aux is not a type: %s", v.long_string())
    }
    if not t.has_pointers() {
        return false
    }
    let dst = v.args[0]
    if is_stack_addr(dst) {
        return false
    }
    if might_contain_heap_pointer(dst, t.size(), v.memory_arg(), zeroes) {
        return true
    }
    when v.op is {
        OP_STORE => {
            if not might_be_heap_pointer(v.args[1]) {
                return false
            }
        }
        OP_ZERO => {
            return false
        }
        OP_MOVE => {
            if not might_contain_heap_pointer(v.args[1], t.size(), v.args[2], zeroes) {
                return false
            }
        }
        _ => {
            v.fatalf("store op unknown: %s", v.long_string())
        }
    }
    return true
}

//go:linkname need_w_bsrc cmd/compile/internal/ssa.needWBsrc
// need_w_bsrc reports whether GC needs to see v when it is the source of a store.
function need_w_bsrc(v: &Value) -> boolean {
    return not is_global_addr(v)
}

//go:linkname need_w_bdst cmd/compile/internal/ssa.needWBdst
// need_w_bdst reports whether GC needs to see what used to be in *ptr when ptr is
// the target of a pointer store.
function need_w_bdst(mutable ptr: &Value, mem: &Value, zeroes: {ID: ZeroRegion}) -> boolean {
    let mutable off: int64 = 0
    while ptr.op == OP_OFF_PTR {
        off += ptr.aux_int
        ptr = ptr.args[0]
    }
    let ptr_size = ptr.block.func.config.ptr_size
    if off % ptr_size != 0 {
        return true
    }
    if off < 0 or off >= 64 * ptr_size {
        return true
    }
    let z = zeroes[mem.id]
    if ptr != z.base {
        return true
    }
    return (z.mask >> ((off / ptr_size) as uint)) & 1 == 0
}

// writebarrier pass inserts write barriers for store ops (Store, Move, Zero)
// when necessary (the condition above). It rewrites store ops to branches
// and runtime calls, like
// if writeBarrier.enabled {
// buf := gcWriteBarrier2()	// Not a regular Go call
// buf[0] = val
// buf[1] = *ptr
// }
// *ptr = val
// A sequence of WB stores for many pointer fields of a single type will
// be emitted together, with a single branch.
function writebarrier(mutable f: &Func) {
    if not f.fe.use_write_barrier() {
        return
    }
    // Number of write buffer entries we can request at once.
    // Must match runtime/mwbbuf.go:wbMaxEntriesPerCall.
    // It must also match the number of instances of runtime.gcWriteBarrier{X}.
    const MAX_ENTRIES = 8
    let mutable sb: &Value = nil
    let mutable sp: &Value = nil
    let mutable wbaddr: &Value = nil
    let mutable const0: &Value = nil
    let mutable cgo_check_ptr_write: &obj::LSym = nil
    let mutable cgo_check_memmove: &obj::LSym = nil
    let mutable wb_zero: &obj::LSym = nil
    let mutable wb_move: &obj::LSym = nil
    let mutable stores: [&Value] = nil
    let mutable after: [&Value] = nil
    let mutable sset: &SparseSet = nil
    let mutable sset2: &SparseSet = nil
    let mutable store_number: [int32] = nil
    let mutable select1 = f.cache.alloc_value_slice(f.num_values())
    defer function() {
        f.cache.free_value_slice(select1)
    }()
    for b in f.blocks {
        for v in b.values {
            if v.op != OP_SELECT_N {
                continue
            }
            if v.aux_int != 1 {
                continue
            }
            select1[v.args[0].id] = v
        }
    }
    let zeroes = f.compute_zero_map(select1)
    for b in f.blocks {
        let mutable n_w_bops = 0
        for v in b.values {
            when v.op is {
                OP_STORE | OP_MOVE | OP_ZERO => {
                    if needwb(v, zeroes) {
                        when v.op is {
                            OP_STORE => {
                                v.op = OP_STORE_WB
                            }
                            OP_MOVE => {
                                v.op = OP_MOVE_WB
                            }
                            OP_ZERO => {
                                v.op = OP_ZERO_WB
                            }
                        }
                        n_w_bops += 1
                    }
                }
            }
        }
        if n_w_bops == 0 {
            continue
        }
        if wbaddr == nil {
            let initpos = f.entry.pos
            (sp, sb) = f.sp_sb()
            let wbsym = f.fe.syslook("writeBarrier")
            wbaddr = f.entry.new_value1_a(initpos, OP_ADDR, f.config.types.u_int32_ptr, wbsym, sb)
            wb_zero = f.fe.syslook("wbZero")
            wb_move = f.fe.syslook("wbMove")
            if buildcfg::experiment.flags.cgo_check2 {
                cgo_check_ptr_write = f.fe.syslook("cgoCheckPtrWrite")
                cgo_check_memmove = f.fe.syslook("cgoCheckMemmove")
            }
            const0 = f.const_int32(f.config.types.u_int32, 0)
            sset = f.new_sparse_set(f.num_values())
            defer f.ret_sparse_set(sset)
            sset2 = f.new_sparse_set(f.num_values())
            defer f.ret_sparse_set(sset2)
            store_number = f.cache.alloc_int32_slice(f.num_values())
            defer f.cache.free_int32_slice(store_number)
        }
        b.values = store_order(b.values, sset, store_number)
        label 'again:
        let mutable last: &Value = nil
        let mutable start: integer = 0
        let mutable end: integer = 0
        let mutable non_ptr_stores: integer = 0
        let values = b.values
        let mutable has_move = false
        label 'find_seq:
        let mutable i = values.length() - 1
        while i >= 0 {
            let w = values[i]
            when w.op is {
                OP_STORE_WB | OP_MOVE_WB | OP_ZERO_WB => {
                    start = i
                    if last == nil {
                        last = w
                        end = i + 1
                    }
                    non_ptr_stores = 0
                    if w.op == OP_MOVE_WB {
                        has_move = true
                    }
                }
                OP_VAR_DEF | OP_VAR_LIVE => {
                    i -= 1
                    continue
                }
                OP_STORE => {
                    if last == nil {
                        i -= 1
                        continue
                    }
                    non_ptr_stores += 1
                    if non_ptr_stores > 2 {
                        break 'find_seq
                    }
                    if has_move {
                        break 'find_seq
                    }
                }
                _ => {
                    if last == nil {
                        i -= 1
                        continue
                    }
                    break 'find_seq
                }
            }
            i -= 1
        }
        stores = stores[..<0].extend(b.values[start..<end])
        after = after[..<0].extend(b.values[end..])
        b.values = b.values[..<start]
        let mutable mem = stores[0].memory_arg()
        let pos = stores[0].pos
        let mutable nilcheck: &Value = nil
        let mutable nilcheck_then: &Value = nil
        let mutable nilcheck_end: &Value = nil
        {
            let a = stores[0].args[0]
            if a.op == OP_NIL_CHECK and a.args[1] == mem {
                nilcheck = a
            }
        }
        // If the source of a MoveWB is volatile (will be clobbered by a
        // function call), we need to copy it to a temporary location, as
        // marshaling the args of wbMove might clobber the value we're
        // trying to move.
        // Look for volatile source, copy it to temporary before we check
        // the write barrier flag.
        // It is unlikely to have more than one of them. Just do a linear
        // search instead of using a map.
        // See issue 15854.
        struct VolatileCopy {
            src: &Value,
            tmp: &Value,
        }
        let mutable volatiles: [VolatileCopy] = nil
        if not (f.abi_default == f.abi1 and f.config.int_param_regs.length() >= 3) {
            label 'copy_loop:
            for w in stores {
                if w.op == OP_MOVE_WB {
                    let mutable val = w.args[1]
                    if is_volatile(val) {
                        for c in volatiles {
                            if val == c.src {
                                continue 'copy_loop
                            }
                        }
                        let mutable t = val.type.elem()
                        let tmp = f.new_local(w.pos, t)
                        mem = b.new_value1_a(w.pos, OP_VAR_DEF, types::type_mem, tmp, mem)
                        let tmpaddr = b.new_value2_a(w.pos, OP_LOCAL_ADDR, t.ptr_to(), tmp, sp, mem)
                        let siz = t.size()
                        mem = b.new_value3_i(w.pos, OP_MOVE, types::type_mem, siz, tmpaddr, val, mem)
                        mem.aux = t
                        volatiles = volatiles.appending(VolatileCopy { src: val, tmp: tmpaddr })
                    }
                }
            }
        }
        let mutable b_then = f.new_block(BLOCK_PLAIN)
        let mutable b_end = f.new_block(b.kind)
        b_then.pos = pos
        b_end.pos = b.pos
        b.pos = pos
        b_end.copy_controls(b)
        b_end.likely = b.likely
        for e in b.succs {
            b_end.succs = b_end.succs.appending(e)
            e.b.preds[e.i].b = b_end
        }
        let cfgtypes = &f.config.types
        let mutable flag = b.new_value2(pos, OP_LOAD, cfgtypes.u_int32, wbaddr, mem)
        flag = b.new_value2(pos, OP_NEQ32, cfgtypes.bool, flag, const0)
        b.kind = BLOCK_IF
        b.set_control(flag)
        b.likely = BRANCH_UNLIKELY
        b.succs = b.succs[..<0]
        b.add_edge_to(b_then)
        b.add_edge_to(b_end)
        b_then.add_edge_to(b_end)
        let mutable mem_then = mem
        if nilcheck != nil {
            nilcheck_then = b_then.new_value2(nilcheck.pos, OP_NIL_CHECK, nilcheck.type, nilcheck.args[0], mem_then)
        }
        let mutable srcs = sset
        srcs.clear()
        let mutable dsts = sset2
        dsts.clear()
        // Buffer up entries that we need to put in the write barrier buffer.
        struct Write {
            ptr: &Value,
            pos: src::XPos,
        }
        let write_store: [Write; MAX_ENTRIES] = ([Write; 8])::zero()
        let mutable writes = write_store[..<0]
        let flush = function() {
            if writes.length() == 0 {
                return
            }
            let t = types::new_tuple(types::types[types::TUINTPTR].ptr_to(), types::type_mem)
            let call = b_then.new_value1_i(pos, OP_WB, t, writes.length() as int64, mem_then)
            let cur_ptr = b_then.new_value1(pos, OP_SELECT0, types::types[types::TUINTPTR].ptr_to(), call)
            mem_then = b_then.new_value1(pos, OP_SELECT1, types::type_mem, call)
            for (i, write) in writes {
                let wbuf = b_then.new_value1_i(write.pos, OP_OFF_PTR, types::types[types::TUINTPTR].ptr_to(), (i as int64) * f.config.ptr_size, cur_ptr)
                mem_then = b_then.new_value3_a(write.pos, OP_STORE, types::type_mem, types::types[types::TUINTPTR], wbuf, write.ptr, mem_then)
            }
            writes = writes[..<0]
        }
        let add_entry = function(pos: src::XPos, ptr: &Value) {
            writes = writes.appending(Write { ptr: ptr, pos: pos })
            if writes.length() == MAX_ENTRIES {
                flush()
            }
        }
        for w in stores {
            if w.op != OP_STORE_WB {
                continue
            }
            let pos = w.pos
            let mutable ptr = w.args[0]
            let val = w.args[1]
            if not srcs.contains(val.id) and need_w_bsrc(val) {
                srcs.add(val.id)
                add_entry(pos, val)
            }
            if not dsts.contains(ptr.id) and need_w_bdst(ptr, w.args[2], zeroes) {
                dsts.add(ptr.id)
                if ptr == nilcheck {
                    ptr = nilcheck_then
                }
                let old_val = b_then.new_value2(pos, OP_LOAD, types::types[types::TUINTPTR], ptr, mem_then)
                add_entry(pos, old_val)
            }
            f.fe.func().set_wb_pos(pos)
            n_w_bops -= 1
        }
        flush()
        for w in stores {
            let pos = w.pos
            let mutable dst = w.args[0]
            if dst == nilcheck {
                dst = nilcheck_then
            }
            when w.op is {
                OP_ZERO_WB => {
                    let typ = reflectdata::type_linksym(assert_as<&types::Type>(w.aux))
                    let taddr = b.new_value1_a(pos, OP_ADDR, b.func.config.types.uintptr, typ, sb)
                    mem_then = wbcall(pos, b_then, wb_zero, sp, mem_then, taddr, dst)
                    f.fe.func().set_wb_pos(pos)
                    n_w_bops -= 1
                }
                OP_MOVE_WB => {
                    let mutable src = w.args[1]
                    if is_volatile(src) {
                        for c in volatiles {
                            if src == c.src {
                                src = c.tmp
                                break
                            }
                        }
                    }
                    let typ = reflectdata::type_linksym(assert_as<&types::Type>(w.aux))
                    let taddr = b.new_value1_a(pos, OP_ADDR, b.func.config.types.uintptr, typ, sb)
                    mem_then = wbcall(pos, b_then, wb_move, sp, mem_then, taddr, dst, src)
                    f.fe.func().set_wb_pos(pos)
                    n_w_bops -= 1
                }
            }
        }
        mem = b_end.new_value2(pos, OP_PHI, types::type_mem, mem, mem_then)
        if nilcheck != nil {
            nilcheck_end = b_end.new_value2(nilcheck.pos, OP_NIL_CHECK, nilcheck.type, nilcheck.args[0], mem)
        }
        for w in stores {
            let pos = w.pos
            let mutable dst = w.args[0]
            if dst == nilcheck {
                dst = nilcheck_end
            }
            when w.op is {
                OP_STORE_WB => {
                    let val = w.args[1]
                    if buildcfg::experiment.flags.cgo_check2 {
                        mem = wbcall(pos, b_end, cgo_check_ptr_write, sp, mem, dst, val)
                    }
                    mem = b_end.new_value3_a(pos, OP_STORE, types::type_mem, w.aux, dst, val, mem)
                }
                OP_ZERO_WB => {
                    mem = b_end.new_value2_i(pos, OP_ZERO, types::type_mem, w.aux_int, dst, mem)
                    mem.aux = w.aux
                }
                OP_MOVE_WB => {
                    let mutable src = w.args[1]
                    if is_volatile(src) {
                        for c in volatiles {
                            if src == c.src {
                                src = c.tmp
                                break
                            }
                        }
                    }
                    if buildcfg::experiment.flags.cgo_check2 {
                        let typ = reflectdata::type_linksym(assert_as<&types::Type>(w.aux))
                        let taddr = b.new_value1_a(pos, OP_ADDR, b.func.config.types.uintptr, typ, sb)
                        mem = wbcall(pos, b_end, cgo_check_memmove, sp, mem, taddr, dst, src)
                    }
                    mem = b_end.new_value3_i(pos, OP_MOVE, types::type_mem, w.aux_int, dst, src, mem)
                    mem.aux = w.aux
                }
                OP_VAR_DEF | OP_VAR_LIVE => {
                    mem = b_end.new_value1_a(pos, w.op, types::type_mem, w.aux, mem)
                }
                OP_STORE => {
                    let val = w.args[1]
                    mem = b_end.new_value3_a(pos, OP_STORE, types::type_mem, w.aux, dst, val, mem)
                }
            }
        }
        b_end.values = b_end.values.appending(last)
        last.block = b_end
        last.reset(OP_W_BEND)
        last.pos = last.pos.with_not_stmt()
        last.type = types::type_mem
        last.add_arg(mem)
        for w in stores {
            if w != last {
                w.reset_args()
            }
        }
        for w in stores {
            if w != last {
                f.free_value(w)
            }
        }
        if nilcheck != nil and nilcheck.uses == 0 {
            nilcheck.reset(OP_INVALID)
        }
        b_end.values = b_end.values.extend(after)
        for w in after {
            w.block = b_end
        }
        if n_w_bops > 0 {
            jump 'again
        }
    }
}

// Func.compute_zero_map returns a map from an ID of a memory value to
// a set of locations that are known to be zeroed at that memory value.
function (f: &Func).compute_zero_map(select1: [&Value]) -> {ID: ZeroRegion} {
    let ptr_size = f.config.ptr_size
    let mutable zeroes = ({ID: ZeroRegion})::new()
    for b in f.blocks {
        for v in b.values {
            {
                let (mem, ok) = is_new_object(v, select1)
                if ok {
                    if types::local_pkg.path == "runtime" and v.type.is_unsafe_ptr() {
                        continue
                    }
                    let nptr = min(64, v.type.elem().size() / ptr_size)
                    zeroes[mem.id] = ZeroRegion { base: v, mask: (1 << (nptr as uint)) - 1 }
                }
            }
        }
    }
    loop {
        let mutable changed = false
        for b in f.blocks {
            for v in b.values {
                if v.op != OP_STORE {
                    continue
                }
                let (mutable z, ok) = zeroes[v.memory_arg().id]
                if not ok {
                    continue
                }
                let mutable ptr = v.args[0]
                let mutable off: int64 = 0
                let mutable size = (assert_as<&types::Type>(v.aux)).size()
                while ptr.op == OP_OFF_PTR {
                    off += ptr.aux_int
                    ptr = ptr.args[0]
                }
                if ptr != z.base {
                    continue
                }
                {
                    let d = off % ptr_size
                    if d != 0 {
                        off -= d
                        size += d
                    }
                }
                {
                    let d = size % ptr_size
                    if d != 0 {
                        size += ptr_size - d
                    }
                }
                let minimum = max(off, 0)
                let maximum = min(off + size, 64 * ptr_size)
                {
                    let mutable i = minimum
                    while i < maximum {
                        let bit = i / ptr_size
                        z.mask &= ~(1 << (bit as uint))
                        i += ptr_size
                    }
                }
                if z.mask == 0 {
                    continue
                }
                if zeroes[v.id] != z {
                    zeroes[v.id] = z
                    changed = true
                }
            }
        }
        if not changed {
            break
        }
    }
    if f.pass.debug > 0 {
        fmt::printf("func %s\n", f.name)
        for (mem, z) in zeroes {
            fmt::printf("  memory=v%d ptr=%v zeromask=%b\n", mem, z.base, z.mask)
        }
    }
    return zeroes
}

// wbcall emits write barrier runtime call in b, returns memory.
function wbcall(pos: src::XPos, mutable b: &Block, fn: &obj::LSym, sp: &Value, mutable mem: &Value, mutable args: [&Value]...) -> &Value {
    let config = b.func.config
    let mutable typ = config.types.uintptr
    let nargs = args.length()
    let in_regs = b.func.abi_default == b.func.abi1 and config.int_param_regs.length() >= 3
    if not in_regs {
        let mutable off = config.ctxt_field.arch.arch.fixed_frame_size
        for arg in args {
            let stkaddr = b.new_value1_i(pos, OP_OFF_PTR, typ.ptr_to(), off, sp)
            mem = b.new_value3_a(pos, OP_STORE, types::type_mem, typ, stkaddr, arg, mem)
            off += typ.size()
        }
        args = args[..<0]
    }
    args = args.appending(mem)
    let mutable arg_types = ([&types::Type])::with_length_and_capacity(nargs, 3)
    {
        let mutable i = 0
        while i < nargs {
            arg_types[i] = typ
            i += 1
        }
    }
    let mutable call = b.new_value0_a(pos, OP_STATIC_CALL, types::type_result_mem, static_aux_call(fn, b.func.abi_default.abi_analyze_types(arg_types, nil)))
    call.add_args(args...)
    call.aux_int = (nargs as int64) * typ.size()
    return b.new_value1_i(pos, OP_SELECT_N, types::type_mem, 0, call)
}

//go:linkname is_stack_addr cmd/compile/internal/ssa.IsStackAddr
// is_stack_addr reports whether v is known to be an address of a stack slot.
export function is_stack_addr(mutable v: &Value) -> boolean {
    while v.op == OP_OFF_PTR or v.op == OP_ADD_PTR or v.op == OP_PTR_INDEX or v.op == OP_COPY {
        v = v.args[0]
    }
    when v.op is {
        OP_SP | OP_LOCAL_ADDR | OP_SELECT_N_ADDR | OP_GET_CALLER_SP => {
            return true
        }
    }
    return false
}

//go:linkname is_global_addr cmd/compile/internal/ssa.IsGlobalAddr
// is_global_addr reports whether v is known to be an address of a global (or nil).
export function is_global_addr(mutable v: &Value) -> boolean {
    while v.op == OP_OFF_PTR or v.op == OP_ADD_PTR or v.op == OP_PTR_INDEX or v.op == OP_COPY {
        v = v.args[0]
    }
    if v.op == OP_ADDR and v.args[0].op == OP_SB {
        return true
    }
    if v.op == OP_CONST_NIL {
        return true
    }
    if v.op == OP_LOAD and is_read_only_global_addr(v.args[0]) {
        return true
    }
    return false
}

//go:linkname is_read_only_global_addr cmd/compile/internal/ssa.IsReadOnlyGlobalAddr
// is_read_only_global_addr reports whether v is known to be an address of a read-only global.
export function is_read_only_global_addr(v: &Value) -> boolean {
    if v.op == OP_CONST_NIL {
        return true
    }
    if v.op == OP_ADDR and v.aux != nil and (assert_as<&obj::LSym>(v.aux)).type == objabi::SRODATA {
        return true
    }
    return false
}

//go:linkname is_new_object cmd/compile/internal/ssa.IsNewObject
// is_new_object reports whether v is a pointer to a freshly allocated & zeroed object,
// if so, also returns the memory state mem at which v is zero.
export function is_new_object(mutable v: &Value, select1: [&Value]) -> (&Value, boolean) {
    let mutable mem: &Value = nil
    let f = v.block.func
    let c = f.config
    if f.abi_default == f.abi1 and c.int_param_regs.length() >= 1 {
        if v.op != OP_SELECT_N or v.aux_int != 0 {
            return (nil, false)
        }
        mem = select1[v.args[0].id]
        if mem == nil {
            return (nil, false)
        }
    } else {
        if v.op != OP_LOAD {
            return (nil, false)
        }
        mem = v.memory_arg()
        if mem.op != OP_SELECT_N {
            return (nil, false)
        }
        if mem.type != types::type_mem {
            return (nil, false)
        }
    }
    let call = mem.args[0]
    if call.op != OP_STATIC_CALL {
        return (nil, false)
    }
    let mutable num_parameters: int64 = 0
    when {
        is_new_object_inner(call.aux) => {
            num_parameters = 1
        }
        is_specialized_malloc(call.aux) and not v.type.is_unsafe_ptr() => {
            num_parameters = 3
        }
        _ => {
            return (nil, false)
        }
    }
    if f.abi_default == f.abi1 and c.int_param_regs.length() >= 1 {
        if v.args[0] == call {
            return (mem, true)
        }
        return (nil, false)
    }
    if v.args[0].op != OP_OFF_PTR {
        return (nil, false)
    }
    if v.args[0].args[0].op != OP_SP {
        return (nil, false)
    }
    if v.args[0].aux_int != c.ctxt_field.arch.arch.fixed_frame_size + num_parameters * c.reg_size {
        return (nil, false)
    }
    return (mem, true)
}

//go:linkname is_sanitizer_safe_addr cmd/compile/internal/ssa.IsSanitizerSafeAddr
// is_sanitizer_safe_addr reports whether v is known to be an address
// that doesn't need instrumentation.
export function is_sanitizer_safe_addr(mutable v: &Value) -> boolean {
    while v.op == OP_OFF_PTR or v.op == OP_ADD_PTR or v.op == OP_PTR_INDEX or v.op == OP_COPY {
        v = v.args[0]
    }
    when v.op is {
        OP_SP | OP_LOCAL_ADDR | OP_SELECT_N_ADDR => {
            return true
        }
        OP_I_TAB | OP_STRING_PTR | OP_GET_CLOSURE_PTR => {
            return true
        }
        OP_ADDR => {
            let vt = (assert_as<&obj::LSym>(v.aux)).type
            return vt == objabi::SRODATA or vt == objabi::SLIBFUZZER_8_BIT_COUNTER or vt == objabi::SCOVERAGE_COUNTER or vt == objabi::SCOVERAGE_AUXVAR
        }
    }
    return false
}

//go:linkname is_volatile cmd/compile/internal/ssa.isVolatile
// is_volatile reports whether v is a pointer to argument region on stack which
// will be clobbered by a function call.
function is_volatile(mutable v: &Value) -> boolean {
    while v.op == OP_OFF_PTR or v.op == OP_ADD_PTR or v.op == OP_PTR_INDEX or v.op == OP_COPY or v.op == OP_SELECT_N_ADDR {
        v = v.args[0]
    }
    return v.op == OP_SP
}
