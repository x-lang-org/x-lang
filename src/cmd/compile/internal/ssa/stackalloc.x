// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// TODO: live at start of block instead?

// Translated from go1.27.5 src/cmd/compile/internal/ssa/stackalloc.go
module ssa

import cmd.compile.internal.ir
import cmd.compile.internal.types
import cmd.internal.src
import fmt
import unsafe as _

struct StackAllocState {
    f: &Func,
    live: [[ID]],
    values: [StackValState],
    interfere: [[ID]],
    names: [LocalSlot],
    n_arg_slot: int32,
    n_not_need: int32,
    n_named_slot: int32,
    n_reuse: int32,
    n_auto: int32,
    n_self_interfere: int32,
}

//go:linkname new_stack_alloc_state cmd/compile/internal/ssa.newStackAllocState
function new_stack_alloc_state(f: &Func) -> &StackAllocState {
    let s = f.cache.stack_alloc_state
    if s == nil {
        return &StackAllocState {}
    }
    if s.f != nil {
        f.fe.fatalf(src::no_x_pos, "newStackAllocState called without previous free")
    }
    return s
}

//go:linkname put_stack_alloc_state cmd/compile/internal/ssa.putStackAllocState
function put_stack_alloc_state(mutable s: &StackAllocState) {
    s.values.clear()
    s.interfere.clear()
    s.names.clear()
    s.f.cache.stack_alloc_state = s
    s.f = nil
    s.live = nil
    (s.n_arg_slot, s.n_not_need, s.n_named_slot, s.n_reuse, s.n_auto, s.n_self_interfere) = (0, 0, 0, 0, 0, 0)
}

struct StackValState {
    typ: &types::Type,
    spill: &Value,
    need_slot: boolean,
    is_arg: boolean,
    def_block: ID,
    use_blocks: [StackUseBlock],
}

// StackValState.add_use_block adds a block to the set of blocks that uses this value.
// Note that we only loosely enforce the set property by checking the last
// block that was appended to the list and duplicates may occur.
// Because we add values block by block (barring phi-nodes), the number of duplicates is
// small and we deduplicate as part of the liveness algorithm later anyway.
function (mutable sv: &StackValState).add_use_block(b: &Block, liveout: boolean) {
    let entry = StackUseBlock { b: b, liveout: liveout }
    if sv.use_blocks == nil or sv.use_blocks[sv.use_blocks.length() - 1] != entry {
        sv.use_blocks = sv.use_blocks.appending(StackUseBlock { b: b, liveout: liveout })
    }
}

struct StackUseBlock {
    b: &Block,
    liveout: boolean,
}

// stackalloc allocates storage in the stack frame for
// all Values that did not get a register.
// Returns a map from block ID to the stack values live at the end of that block.
function stackalloc(mutable f: &Func, spill_live: [[ID]]) -> [[ID]] {
    if f.pass.debug > STACK_DEBUG {
        fmt::println("before stackalloc")
        fmt::println(f.string())
    }
    let mutable s = new_stack_alloc_state(f)
    s.init(f, spill_live)
    defer put_stack_alloc_state(s)
    s.stackalloc()
    if f.pass.stats > 0 {
        f.log_stat("stack_alloc_stats", s.n_arg_slot, "arg_slots", s.n_not_need, "slot_not_needed", s.n_named_slot, "named_slots", s.n_auto, "auto_slots", s.n_reuse, "reused_slots", s.n_self_interfere, "self_interfering")
    }
    return s.live
}

function (mutable s: &StackAllocState).init(mutable f: &Func, spill_live: [[ID]]) {
    s.f = f
    {
        let n = f.num_values()
        if s.values.capacity() >= n {
            s.values = s.values[..<n]
        } else {
            s.values = ([StackValState])::with_length(n)
        }
    }
    for b in f.blocks {
        for v in b.values {
            s.values[v.id].typ = v.type
            s.values[v.id].need_slot = not v.type.is_memory() and not v.type.is_void() and not v.type.is_flags() and f.get_home(v.id) == nil and not v.rematerializeable() and not v.on_wasm_stack
            s.values[v.id].is_arg = has_any_arg_op(v)
            s.values[v.id].def_block = b.id
            if f.pass.debug > STACK_DEBUG and s.values[v.id].need_slot {
                fmt::printf("%s needs a stack slot\n", v)
            }
            if v.op == OP_STORE_REG {
                s.values[v.args[0].id].spill = v
            }
        }
    }
    s.compute_live(spill_live)
    s.build_interference_graph()
}

function (mutable s: &StackAllocState).stackalloc() {
    let mutable f = s.f
    {
        let n = f.num_values()
        if s.names.capacity() >= n {
            s.names = s.names[..<n]
        } else {
            s.names = ([LocalSlot])::with_length(n)
        }
    }
    let mutable names = s.names
    let empty = LocalSlot {}
    for name in f.names {
        for v in f.named_values[*name] {
            if v.op == OP_ARG_INT_REG or v.op == OP_ARG_FLOAT_REG {
                let aux = assert_as<&AuxNameOffset>(v.aux)
                if name.n != aux.name or name.off != aux.offset {
                    if f.pass.debug > STACK_DEBUG {
                        fmt::printf("stackalloc register arg %s skipping name %s\n", v, name)
                    }
                    continue
                }
            } else if name.n.class == ir::PPARAM and v.op != OP_ARG {
                if f.pass.debug > STACK_DEBUG {
                    fmt::printf("stackalloc PPARAM name %s skipping non-Arg %s\n", name, v)
                }
                continue
            }
            if names[v.id] == empty {
                if f.pass.debug > STACK_DEBUG {
                    fmt::printf("stackalloc value %s to name %s\n", v, *name)
                }
                names[v.id] = *name
            }
        }
    }
    for v in f.entry.values {
        if not has_any_arg_op(v) {
            continue
        }
        if v.aux == nil {
            f.fatalf("%s has nil Aux\n", v.long_string())
        }
        if v.op == OP_ARG {
            let loc = LocalSlot { n: assert_as<&ir::Name>(v.aux), type: v.type, off: v.aux_int }
            if f.pass.debug > STACK_DEBUG {
                fmt::printf("stackalloc OpArg %s to %s\n", v, loc)
            }
            f.set_home(v, loc)
            continue
        }
    }
    let mutable locations = ({string: [LocalSlot]})::new()
    let mutable slots = f.cache.alloc_int_slice(f.num_values())
    defer f.cache.free_int_slice(slots)
    for i in 0..<slots.length() {
        slots[i] = -1
    }
    let mutable used = f.cache.alloc_bool_slice(f.num_values())
    defer f.cache.free_bool_slice(used)
    for b in f.blocks {
        for v in b.values {
            if not s.values[v.id].need_slot {
                s.n_not_need += 1
                continue
            }
            if has_any_arg_op(v) {
                s.n_arg_slot += 1
                continue
            }
            let mutable name = LocalSlot {}
            if v.op == OP_STORE_REG {
                name = names[v.args[0].id]
            } else {
                name = names[v.id]
            }
            if name.n != nil and v.type.compare(name.type) == types::CM_PEQ {
                for id in s.interfere[v.id] {
                    let h = f.get_home(id)
                    if h != nil and (assert_as<LocalSlot>(h)).n == name.n and (assert_as<LocalSlot>(h)).off == name.off {
                        s.n_self_interfere += 1
                        jump 'noname
                    }
                }
                if f.pass.debug > STACK_DEBUG {
                    fmt::printf("stackalloc %s to %s\n", v, name)
                }
                s.n_named_slot += 1
                f.set_home(v, name)
                continue
            }
            label 'noname:
            let type_key = v.type.link_string()
            let mutable locs = locations[type_key]
            {
                let mutable i = 0
                while i < locs.length() {
                    used[i] = false
                    i += 1
                }
            }
            for xid in s.interfere[v.id] {
                let slot = slots[xid]
                if slot >= 0 {
                    used[slot] = true
                }
            }
            let mutable i: integer = 0
            {
                i = 0
                while i < locs.length() {
                    if not used[i] {
                        s.n_reuse += 1
                        break
                    }
                    i += 1
                }
            }
            if i == locs.length() {
                s.n_auto += 1
                locs = locs.appending(LocalSlot { n: f.new_local(v.pos, v.type), type: v.type, off: 0 })
                locations[type_key] = locs
            }
            let loc = locs[i]
            if f.pass.debug > STACK_DEBUG {
                fmt::printf("stackalloc %s to %s\n", v, loc)
            }
            f.set_home(v, loc)
            slots[v.id] = i
        }
    }
}

// StackAllocState.compute_live computes a map from block ID to a list of
// stack-slot-needing value IDs live at the end of that block.
function (mutable s: &StackAllocState).compute_live(spill_live: [[ID]]) {
    let mutable f = s.f
    for b in f.blocks {
        for spillvid in spill_live[b.id] {
            let mutable val = &s.values[spillvid]
            val.add_use_block(b, true)
        }
        for v in b.values {
            for (i, a) in v.args {
                let mutable val = &s.values[a.id]
                let mutable use_block = b
                let mutable force_liveout = false
                if v.op == OP_PHI {
                    use_block = b.preds[i].b
                    force_liveout = true
                    {
                        let spill = val.spill
                        if spill != nil {
                            s.values[spill.id].add_use_block(use_block, true)
                        }
                    }
                }
                if not val.need_slot {
                    continue
                }
                val.add_use_block(use_block, force_liveout)
            }
        }
    }
    s.live = ([[ID]])::with_length(f.num_blocks())
    let push = function(bid: ID, vid: ID) {
        let mutable l = s.live[bid]
        if l == nil or l[l.length() - 1] != vid {
            l = l.appending(vid)
            s.live[bid] = l
        }
    }
    let mutable seen = f.new_sparse_set(f.num_blocks())
    defer f.ret_sparse_set(seen)
    let alloced_bqueue = f.cache.alloc_block_slice(f.num_blocks())
    defer f.cache.free_block_slice(alloced_bqueue)
    let mutable bqueue = alloced_bqueue[..<0].with_max_capacity(f.num_blocks())
    for (vid, v) in s.values {
        if not v.need_slot {
            continue
        }
        seen.clear()
        bqueue = bqueue[..<0]
        for b in v.use_blocks {
            if b.liveout {
                push(b.b.id, vid as ID)
            }
            bqueue = bqueue.appending(b.b)
        }
        while bqueue.length() > 0 {
            let work = bqueue[bqueue.length() - 1]
            bqueue = bqueue[..<bqueue.length() - 1]
            if seen.contains(work.id) or work.id == v.def_block {
                continue
            }
            seen.add(work.id)
            for e in work.preds {
                push(e.b.id, vid as ID)
                bqueue = bqueue.appending(e.b)
            }
        }
    }
    if s.f.pass.debug > STACK_DEBUG {
        for b in s.f.blocks {
            fmt::printf("stacklive %s %v\n", b, s.live[b.id])
        }
    }
}

function (f: &Func).get_home(vid: ID) -> Location {
    if vid as integer >= f.reg_alloc.length() {
        return nil
    }
    return f.reg_alloc[vid]
}

function (mutable f: &Func).set_home(v: &Value, loc: Location) {
    while v.id >= f.reg_alloc.length() as ID {
        f.reg_alloc = f.reg_alloc.appending(nil)
    }
    f.reg_alloc[v.id] = loc
}

function (mutable s: &StackAllocState).build_interference_graph() {
    let mutable f = s.f
    {
        let n = f.num_values()
        if s.interfere.capacity() >= n {
            s.interfere = s.interfere[..<n]
        } else {
            s.interfere = ([[ID]])::with_length(n)
        }
    }
    let mutable live = f.new_sparse_set(f.num_values())
    defer f.ret_sparse_set(live)
    for b in f.blocks {
        live.clear()
        live.add_all(s.live[b.id])
        {
            let mutable i = b.values.length() - 1
            while i >= 0 {
                let v = b.values[i]
                if s.values[v.id].need_slot {
                    live.remove(v.id)
                    for id in live.contents() {
                        if s.values[v.id].typ.compare(s.values[id].typ) == types::CM_PEQ or has_any_arg_op(v) or s.values[id].is_arg {
                            s.interfere[v.id] = s.interfere[v.id].appending(id)
                            s.interfere[id] = s.interfere[id].appending(v.id)
                        }
                    }
                }
                for a in v.args {
                    if s.values[a.id].need_slot {
                        live.add(a.id)
                    }
                }
                if has_any_arg_op(v) and s.values[v.id].need_slot {
                    live.add(v.id)
                }
                i -= 1
            }
        }
    }
    if f.pass.debug > STACK_DEBUG {
        for (vid, i) in s.interfere {
            if i.length() > 0 {
                fmt::printf("v%d interferes with", vid)
                for x in i {
                    fmt::printf(" v%d", x)
                }
                fmt::println()
            }
        }
    }
}

//go:linkname has_any_arg_op cmd/compile/internal/ssa.hasAnyArgOp
function has_any_arg_op(v: &Value) -> boolean {
    return v.op == OP_ARG or v.op == OP_ARG_INT_REG or v.op == OP_ARG_FLOAT_REG
}
