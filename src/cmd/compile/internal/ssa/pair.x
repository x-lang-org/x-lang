// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/cmd/compile/internal/ssa/pair.x
module ssa

import cmd.compile.internal.ir
import cmd.compile.internal.types
import cmd.internal.obj
import slices
import unsafe as _

// The pair pass finds memory operations that can be paired up
// into single 2-register memory instructions.
function pair(f: &Func) {
    when f.config.arch is {
        "arm64" => {
        }
        _ => {
            return
        }
    }
    pair_loads(f)
    pair_stores(f)
}

struct PairableLoadInfo {
    width: int64,
    pair: Op,
}

//x:linkname pairable_loads cmd/compile/internal/ssa.pairableLoads
// All pairableLoad ops must take 2 arguments, a pointer and a memory.
// They must also take an offset in Aux/AuxInt.
let pairable_loads: {Op: PairableLoadInfo} = {
    OP_ARM64_MOV_DLOAD: PairableLoadInfo { width: 8, pair: OP_ARM64_LDP },
    OP_ARM64_MOVW_ULOAD: PairableLoadInfo { width: 4, pair: OP_ARM64_LDPW },
    OP_ARM64_MOV_WLOAD: PairableLoadInfo { width: 4, pair: OP_ARM64_LDPSW },
    OP_ARM64_FMOV_DLOAD: PairableLoadInfo { width: 8, pair: OP_ARM64_FLDPD },
    OP_ARM64_FMOV_SLOAD: PairableLoadInfo { width: 4, pair: OP_ARM64_FLDPS },
}

struct PairableStoreInfo {
    width: int64,
    pair: Op,
}

//x:linkname pairable_stores cmd/compile/internal/ssa.pairableStores
// All pairableStore keys must take 3 arguments, a pointer, a value, and a memory.
// All pairableStore values must take 4 arguments, a pointer, 2 values, and a memory.
// They must also take an offset in Aux/AuxInt.
let pairable_stores: {Op: PairableStoreInfo} = {
    OP_ARM64_MOV_DSTORE: PairableStoreInfo { width: 8, pair: OP_ARM64_STP },
    OP_ARM64_MOV_WSTORE: PairableStoreInfo { width: 4, pair: OP_ARM64_STPW },
    OP_ARM64_FMOV_DSTORE: PairableStoreInfo { width: 8, pair: OP_ARM64_FSTPD },
    OP_ARM64_FMOV_SSTORE: PairableStoreInfo { width: 4, pair: OP_ARM64_FSTPS },
}

//x:linkname offset_ok cmd/compile/internal/ssa.offsetOk
// offset_ok returns true if a pair instruction should be used
// for the offset Aux+off, when the data width (of the
// unpaired instructions) is width.
// This function is best-effort. The compiled function must
// still work if offsetOk always returns true.
// TODO: this is currently arm64-specific.
function offset_ok(aux: Aux, mutable off: int64, width: int64) -> boolean {
    if true {
        return true
    }
    if aux != nil {
        {
            let (_, ok) = try_as<&ir::Name>(aux)
            if not ok {
                return false
            }
        }
        if off >= 0 {
            off += 120
        }
    }
    when width is {
        4 => {
            if off >= -256 and off <= 252 and off % 4 == 0 {
                return true
            }
        }
        8 => {
            if off >= -512 and off <= 504 and off % 8 == 0 {
                return true
            }
        }
    }
    return false
}

//x:linkname pair_loads cmd/compile/internal/ssa.pairLoads
function pair_loads(f: &Func) {
    let mutable loads: [&Value] = nil
    let mutable aux_i_ds = ({Aux: integer})::new()
    let aux_id = function(aux: Aux) -> integer {
        let (mutable id, ok) = aux_i_ds[aux]
        if not ok {
            id = aux_i_ds.length()
            aux_i_ds[aux] = id
        }
        return id
    }
    for b in f.blocks {
        loads = loads[..<0]
        aux_i_ds.clear()
        for v in b.values {
            let info = pairable_loads[v.op]
            if info.width == 0 {
                continue
            }
            if not offset_ok(v.aux, v.aux_int, info.width) {
                continue
            }
            loads = loads.appending(v)
        }
        if loads.length() < 2 {
            continue
        }
        slices::sort_func(loads, function(x: &Value, y: &Value) -> integer {
            if x.op != y.op {
                return (x.op - y.op) as integer
            }
            if x.args[0].id != y.args[0].id {
                return (x.args[0].id - y.args[0].id) as integer
            }
            if x.args[1].id != y.args[1].id {
                return (x.args[1].id - y.args[1].id) as integer
            }
            if x.aux != nil {
                if y.aux == nil {
                    return 1
                }
                let a = aux_id(x.aux)
                let b = aux_id(y.aux)
                if a != b {
                    return a - b
                }
            } else if y.aux != nil {
                return -1
            }
            return (x.aux_int - y.aux_int) as integer
        })
        {
            let mutable i = 0
            while i < loads.length() - 1 {
                let mutable x = loads[i]
                let mutable y = loads[i + 1]
                if x.op != y.op or x.args[0] != y.args[0] or x.args[1] != y.args[1] {
                    i += 1
                    continue
                }
                if x.aux != y.aux {
                    i += 1
                    continue
                }
                if x.aux_int + pairable_loads[x.op].width != y.aux_int {
                    i += 1
                    continue
                }
                let load = b.new_value2_ia(x.pos, pairable_loads[x.op].pair, types::new_tuple(x.type, y.type), x.aux_int, x.aux, x.args[0], x.args[1])
                x.reset(OP_SELECT0)
                x.set_args1(load)
                y.reset(OP_SELECT1)
                y.set_args1(load)
                i += 1
                i += 1
            }
        }
    }
    // Try to pair a load with a load from a subsequent block.
    // Note that this is always safe to do if the memory arguments match.
    // (But see the memory barrier case below.)
    struct NextBlockKey {
        op: Op,
        ptr: ID,
        mem: ID,
        aux_int: int64,
        aux: any,
    }
    let mutable next_block = ({NextBlockKey: &Value})::new()
    for b in f.blocks {
        if memory_barrier_test(b) {
            continue
        }
        next_block.clear()
        for e in b.succs {
            if e.b.preds.length() > 1 {
                continue
            }
            for v in e.b.values {
                let info = pairable_loads[v.op]
                if info.width == 0 {
                    continue
                }
                if not offset_ok(v.aux, v.aux_int, info.width) {
                    continue
                }
                next_block[NextBlockKey { op: v.op, ptr: v.args[0].id, mem: v.args[1].id, aux_int: v.aux_int, aux: v.aux }] = v
            }
        }
        if next_block.length() == 0 {
            continue
        }
        // don't move too many loads. Each requires a register across a basic block boundary.
        const MAX_MOVED = 4
        let mutable n_moved = 0
        {
            let mutable i = b.values.length() - 1
            while i >= 0 and n_moved < MAX_MOVED {
                let mutable x = b.values[i]
                let info = pairable_loads[x.op]
                if info.width == 0 {
                    i -= 1
                    continue
                }
                if not offset_ok(x.aux, x.aux_int, info.width) {
                    i -= 1
                    continue
                }
                let mutable key = NextBlockKey { op: x.op, ptr: x.args[0].id, mem: x.args[1].id, aux_int: x.aux_int + info.width, aux: x.aux }
                {
                    let mutable y = next_block[key]
                    if y != nil {
                        next_block.remove(key)
                        let load = b.new_value2_ia(x.pos, info.pair, types::new_tuple(x.type, y.type), x.aux_int, x.aux, x.args[0], x.args[1])
                        x.reset(OP_SELECT0)
                        x.set_args1(load)
                        y.reset(OP_COPY)
                        y.set_args1(b.new_value1(y.pos, OP_SELECT1, y.type, load))
                        n_moved += 1
                        i -= 1
                        continue
                    }
                }
                key.aux_int = x.aux_int - info.width
                {
                    let mutable y = next_block[key]
                    if y != nil {
                        next_block.remove(key)
                        let load = b.new_value2_ia(x.pos, info.pair, types::new_tuple(y.type, x.type), y.aux_int, x.aux, x.args[0], x.args[1])
                        x.reset(OP_SELECT1)
                        x.set_args1(load)
                        y.reset(OP_COPY)
                        y.set_args1(b.new_value1(y.pos, OP_SELECT0, y.type, load))
                        n_moved += 1
                        i -= 1
                        continue
                    }
                }
                i -= 1
            }
        }
    }
}

//x:linkname memory_barrier_test cmd/compile/internal/ssa.memoryBarrierTest
function memory_barrier_test(b: &Block) -> boolean {
    if b.kind != BLOCK_ARM64_NZW {
        return false
    }
    let c = b.controls[0]
    if c.op != OP_ARM64_MOVW_ULOAD {
        return false
    }
    {
        let (globl, ok) = try_as<&obj::LSym>(c.aux)
        if ok {
            return globl.name == "runtime.writeBarrier"
        }
    }
    return false
}

//x:linkname pair_stores cmd/compile/internal/ssa.pairStores
// pair_stores merges store instructions.
// It collects stores into a buffer where they can be freely reordered.
// When encountering an instruction that cannot be added to the buffer,
// it pairs the accumulated stores, flushes the buffer, and continues processing.
function pair_stores(mutable f: &Func) {
    let mutable last = f.cache.alloc_bool_slice(f.num_values())
    defer f.cache.free_bool_slice(last)
    let mutable mem_chain = ([&Value])::with_length(0)
    let limit = 100
    let flush_mem_chain = function() {
        if mem_chain.length() < 2 {
            mem_chain = mem_chain[..<0]
            return
        }
        slices::sort_func(mem_chain, function(x: &Value, y: &Value) -> integer {
            return (x.aux_int - y.aux_int) as integer
        })
        let last_idx = mem_chain.length() - 1
        {
            let mutable i = 0
            while i < last_idx {
                let mutable v = mem_chain[i]
                let mutable w = mem_chain[i + 1]
                let info = pairable_stores[v.op]
                let off = v.aux_int
                let mem = v.memory_arg()
                let aux = v.aux
                let pos = v.pos
                let wmem = w.memory_arg()
                if w.op == v.op and w.aux_int == off + info.width {
                    let args: [&Value] = [v.args[0], v.args[1], w.args[1], mem]
                    v.reset(info.pair)
                    v.add_args(args...)
                    v.aux = aux
                    v.aux_int = off
                    v.pos = pos
                    w.reset(OP_COPY)
                    w.set_args1(wmem)
                    i += 1
                }
                i += 1
            }
        }
        mem_chain = mem_chain[..<0]
    }
    let prev_store = function(mutable v: &Value) -> &Value {
        if v.op == OP_INIT_MEM or v.op == OP_PHI {
            return nil
        }
        let m = v.memory_arg()
        if m.block != v.block {
            return nil
        }
        return m
    }
    let store_width = function(op: Op) -> int64 {
        let mutable width: int64 = 0
        when op is {
            OP_ARM64_MOV_DSTORE | OP_ARM64_FMOV_DSTORE => {
                width = 8
            }
            OP_ARM64_MOV_WSTORE | OP_ARM64_FMOV_SSTORE => {
                width = 4
            }
            OP_ARM64_MOV_HSTORE => {
                width = 2
            }
            OP_ARM64_MOV_BSTORE => {
                width = 1
            }
            _ => {
                width = 0
            }
        }
        return width
    }
    for b in f.blocks {
        mem_chain = mem_chain[..<0]
        for v in b.values {
            if v.type.is_memory() {
                last[v.id] = true
            }
        }
        for v in b.values {
            if v.type.is_memory() {
                {
                    let m = prev_store(v)
                    if m != nil {
                        last[m.id] = false
                    }
                }
            }
        }
        let mutable last_mem: &Value = nil
        for v in b.values {
            if last[v.id] {
                last_mem = v
                break
            }
        }
        {
            let mutable v = last_mem
            while v != nil {
                let write_size = store_width(v.op)
                if write_size == 0 {
                    flush_mem_chain()
                    v = prev_store(v)
                    continue
                }
                if (v.uses != 1 and mem_chain.length() > 0) or (mem_chain.length() > 0 and (v.args[0] != mem_chain[0].args[0] or v.aux != mem_chain[0].aux)) or mem_chain.length() == limit {
                    flush_mem_chain()
                }
                for w in mem_chain {
                    let w_write_size = store_width(w.op)
                    if overlap(w.aux_int, w_write_size, v.aux_int, write_size) {
                        flush_mem_chain()
                        break
                    }
                }
                mem_chain = mem_chain.appending(v)
                v = prev_store(v)
            }
        }
        flush_mem_chain()
    }
}
