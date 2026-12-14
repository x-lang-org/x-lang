// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/tighten.go
module ssa

import cmd.compile.internal.base
import unsafe as _

// tighten moves Values closer to the Blocks in which they are used.
// This can reduce the amount of register spilling required,
// if it doesn't also create more live values.
// A Value can be moved to any block that
// dominates all blocks in which it is used.
function tighten(mutable f: &Func) {
    if base::flag.n != 0 and f.blocks.length() < 10000 {
        return
    }
    let mutable can_move = f.cache.alloc_bool_slice(f.num_values())
    defer f.cache.free_bool_slice(can_move)
    let start_mem = f.cache.alloc_value_slice(f.num_blocks())
    defer f.cache.free_value_slice(start_mem)
    let end_mem = f.cache.alloc_value_slice(f.num_blocks())
    defer f.cache.free_value_slice(end_mem)
    let mutable distinct_args = f.new_sparse_set(f.num_values())
    defer f.ret_sparse_set(distinct_args)
    mem_state(f, start_mem, end_mem)
    for b in f.blocks {
        for v in b.values {
            if v.op.is_lowered_get_closure_ptr() {
                continue
            }
            when v.op is {
                OP_PHI | OP_ARG | OP_ARG_INT_REG | OP_ARG_FLOAT_REG | OP_SELECT0 | OP_SELECT1 | OP_SELECT_N => {
                    continue
                }
            }
            if opcode_table[v.op].nil_check {
                continue
            }
            distinct_args.clear()
            for a in v.args {
                if a.need_register() and a.op != OP_SB and a.op != OP_SP {
                    distinct_args.add(a.id)
                }
            }
            if distinct_args.size() >= 2 and not v.type.is_flags() {
                continue
            }
            can_move[v.id] = true
        }
    }
    let mutable lca = make_lc_arange(f)
    let mutable target = f.cache.alloc_block_slice(f.num_values())
    defer f.cache.free_block_slice(target)
    let idom = f.idom()
    let loops = f.loopnest()
    let mutable changed = true
    while changed {
        changed = false
        target.clear()
        for b in f.blocks {
            for v in b.values {
                for (i, a) in v.args {
                    if not can_move[a.id] {
                        continue
                    }
                    let mutable use = b
                    if v.op == OP_PHI {
                        use = b.preds[i].b
                    }
                    if target[a.id] == nil {
                        target[a.id] = use
                    } else {
                        target[a.id] = lca.find(target[a.id], use)
                    }
                }
            }
            for c in b.control_values() {
                if not can_move[c.id] {
                    continue
                }
                if target[c.id] == nil {
                    target[c.id] = b
                } else {
                    target[c.id] = lca.find(target[c.id], b)
                }
            }
        }
        if not loops.has_irreducible {
            for b in f.blocks {
                let origloop = loops.b2l[b.id]
                for v in b.values {
                    let mutable t = target[v.id]
                    if t == nil {
                        continue
                    }
                    let mutable targetloop = loops.b2l[t.id]
                    while targetloop != nil and (origloop == nil or targetloop.depth > origloop.depth) {
                        t = idom[targetloop.header.id]
                        target[v.id] = t
                        targetloop = loops.b2l[t.id]
                    }
                }
            }
        }
        for b in f.blocks {
            {
                let mutable i = 0
                while i < b.values.length() {
                    let mutable v = b.values[i]
                    let mutable t = target[v.id]
                    if t == nil or t == b {
                        i += 1
                        continue
                    }
                    {
                        let mem = v.memory_arg()
                        if mem != nil {
                            if start_mem[t.id] != mem {
                                i += 1
                                continue
                            }
                        }
                    }
                    if f.pass.debug > 0 {
                        b.func.warnl(v.pos, "%v is moved", v.op)
                    }
                    t.values = t.values.appending(v)
                    v.block = t
                    let last = b.values.length() - 1
                    b.values[i] = b.values[last]
                    b.values[last] = nil
                    b.values = b.values[..<last]
                    changed = true
                    i -= 1
                    i += 1
                }
            }
        }
    }
}

//go:linkname phi_tighten cmd/compile/internal/ssa.phiTighten
// phi_tighten moves constants closer to phi users.
// This pass avoids having lots of constants live for lots of the program.
// See issue 16407.
function phi_tighten(f: &Func) {
    for b in f.blocks {
        for v in b.values {
            if v.op != OP_PHI {
                continue
            }
            for (i, a) in v.args {
                if not a.rematerializeable() {
                    continue
                }
                if a.block == b.preds[i].b {
                    continue
                }
                v.set_arg(i, a.copy_into(b.preds[i].b))
            }
        }
    }
}

//go:linkname mem_state cmd/compile/internal/ssa.memState
// mem_state computes the memory state at the beginning and end of each block of
// the function. The memory state is represented by a value of mem type.
// The returned result is stored in startMem and endMem, and endMem is nil for
// blocks with no successors (Exit,Ret,RetJmp blocks). This algorithm is not
// suitable for infinite loop blocks that do not contain any mem operations.
// For example:
// b1:
// (some values)
// plain -> b2
// b2: <- b1 b2
// Plain -> b2
// Algorithm introduction:
// 1. The start memory state of a block is InitMem, a Phi node of type mem or
// an incoming memory value.
// 2. The start memory state of a block is consistent with the end memory state
// of its parent nodes. If the start memory state of a block is a Phi value,
// then the end memory state of its parent nodes is consistent with the
// corresponding argument value of the Phi node.
// 3. The algorithm first obtains the memory state of some blocks in the tree
// in the first step. Then floods the known memory state to other nodes in
// the second step.
function mem_state(mutable f: &Func, mutable start_mem: [&Value], mutable end_mem: [&Value]) {
    let mutable changed = ([&Block])::with_length(0)
    for b in f.blocks {
        for v in b.values {
            let mutable mem: &Value = nil
            if v.op == OP_PHI {
                if v.type.is_memory() {
                    mem = v
                }
            } else if v.op == OP_INIT_MEM {
                mem = v
            } else {
                {
                    let a = v.memory_arg()
                    if a != nil and a.block != b {
                        mem = a
                    }
                }
            }
            if mem != nil {
                {
                    let old = start_mem[b.id]
                    if old != nil {
                        if old == mem {
                            continue
                        }
                        f.fatalf("func %s, startMem[%v] has different values, old %v, new %v", f.name, b, old, mem)
                    }
                }
                start_mem[b.id] = mem
                changed = changed.appending(b)
            }
        }
    }
    while changed.length() != 0 {
        let top = changed[0]
        changed = changed[1..]
        let mem = start_mem[top.id]
        for (i, p) in top.preds {
            let pb = p.b
            if end_mem[pb.id] != nil {
                continue
            }
            if mem.op == OP_PHI and mem.block == top {
                end_mem[pb.id] = mem.args[i]
            } else {
                end_mem[pb.id] = mem
            }
            if start_mem[pb.id] == nil {
                start_mem[pb.id] = end_mem[pb.id]
                changed = changed.appending(pb)
            }
        }
    }
}
