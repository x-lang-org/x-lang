// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/flagalloc.go
module ssa

import unsafe as _

// flagalloc allocates the flag register among all the flag-generating
// instructions. Flag values are recomputed if they need to be
// spilled/restored.
function flagalloc(mutable f: &Func) {
    let mutable end = f.cache.alloc_value_slice(f.num_blocks())
    defer f.cache.free_value_slice(end)
    let po = f.postorder_inner()
    {
        let mutable n = 0
        while n < 2 {
            for b in po {
                let mutable flag: &Value = nil
                for c in b.control_values() {
                    if c.type.is_flags() {
                        if flag != nil {
                            panic("cannot have multiple controls using flags")
                        }
                        flag = c
                    }
                }
                if flag == nil {
                    flag = end[b.id]
                }
                {
                    let mutable j = b.values.length() - 1
                    while j >= 0 {
                        let mutable v = b.values[j]
                        if v == flag {
                            flag = nil
                        }
                        if v.clobbers_flags() {
                            flag = nil
                        }
                        for a in v.args {
                            if a.type.is_flags() {
                                flag = a
                            }
                        }
                        j -= 1
                    }
                }
                if flag != nil {
                    for e in b.preds {
                        let p = e.b
                        end[p.id] = flag
                    }
                }
            }
            n += 1
        }
    }
    for b in f.blocks {
        if b.kind == BLOCK_DEFER {
            end[b.id] = nil
            continue
        }
        for v in b.control_values() {
            if v.type.is_flags() and end[b.id] != v {
                end[b.id] = nil
            }
        }
    }
    let mutable spill = ({ID: boolean})::new()
    for b in f.blocks {
        let mutable flag: &Value = nil
        if b.preds.length() > 0 {
            flag = end[b.preds[0].b.id]
        }
        for v in b.values {
            for a in v.args {
                if not a.type.is_flags() {
                    continue
                }
                if a == flag {
                    continue
                }
                spill[a.id] = true
                flag = a
            }
            if v.clobbers_flags() {
                flag = nil
            }
            if v.type.is_flags() {
                flag = v
            }
        }
        for v in b.control_values() {
            if v != flag and v.type.is_flags() {
                spill[v.id] = true
            }
        }
        {
            let v = end[b.id]
            if v != nil and v != flag {
                spill[v.id] = true
            }
        }
    }
    let mutable remove: [&Value] = nil
    let mutable old_sched: [&Value] = nil
    for b in f.blocks {
        old_sched = old_sched[..<0].extend(b.values)
        b.values = b.values[..<0]
        let mutable flag: &Value = nil
        if b.preds.length() > 0 {
            flag = end[b.preds[0].b.id]
            for e in b.preds[1..] {
                let p = e.b
                if end[p.id] != flag {
                    f.fatalf("live flag in %s's predecessors not consistent", b)
                }
            }
        }
        for v in old_sched {
            if v.op == OP_PHI and v.type.is_flags() {
                f.fatalf("phi of flags not supported: %s", v.long_string())
            }
            if spill[v.id] and v.memory_arg() != nil {
                remove = remove.appending(v)
                if not f.config.split_load(v) {
                    f.fatalf("can't split flag generator: %s", v.long_string())
                }
            }
            for (i, a) in v.args {
                if not a.type.is_flags() {
                    continue
                }
                if a == flag {
                    continue
                }
                let c = copy_flags(a, b)
                v.set_arg(i, c)
                flag = a
            }
            b.values = b.values.appending(v)
            if v.clobbers_flags() {
                flag = nil
            }
            if v.type.is_flags() {
                flag = v
            }
        }
        for (i, v) in b.control_values() {
            if v != flag and v.type.is_flags() {
                remove = remove.appending(v)
                let c = copy_flags(v, b)
                b.replace_control(i, c)
                flag = v
            }
        }
        {
            let v = end[b.id]
            if v != nil and v != flag {
                remove = remove.appending(v)
                copy_flags(v, b)
            }
        }
    }
    for b in f.blocks {
        b.flags_live_at_end = end[b.id] != nil
    }
    {
        let mutable i = 0
        while i < remove.length() {
            let mutable v = remove[i]
            if v.uses == 0 {
                v.reset(OP_INVALID)
                i += 1
                continue
            }
            let last = remove.length() - 1
            remove[i] = remove[last]
            remove[last] = nil
            remove = remove[..<last]
            i -= 1
            i += 1
        }
    }
    if remove.length() == 0 {
        return
    }
    let mutable remove_blocks = f.new_sparse_set(f.num_blocks())
    defer f.ret_sparse_set(remove_blocks)
    for v in remove {
        remove_blocks.add(v.block.id)
    }
    for b in f.blocks {
        if not remove_blocks.contains(b.id) {
            continue
        }
        let mutable i = 0
        {
            let mutable j = 0
            while j < b.values.length() {
                let v = b.values[j]
                if v.op == OP_INVALID {
                    j += 1
                    continue
                }
                b.values[i] = v
                i += 1
                j += 1
            }
        }
        b.truncate_values(i)
    }
}

function (mutable v: &Value).clobbers_flags() -> boolean {
    if opcode_table[v.op].clobber_flags {
        return true
    }
    if v.type.is_tuple() and (v.type.field_type(0).is_flags() or v.type.field_type(1).is_flags()) {
        return true
    }
    return false
}

//go:linkname copy_flags cmd/compile/internal/ssa.copyFlags
// copy_flags copies v (flag generator) into b, returns the copy.
// If v's arg is also flags, copy recursively.
function copy_flags(mutable v: &Value, b: &Block) -> &Value {
    let mutable flags_args = ({integer: &Value})::new()
    for (i, a) in v.args {
        if a.type.is_flags() or a.type.is_tuple() {
            flags_args[i] = copy_flags(a, b)
        }
    }
    let mutable c = v.copy_into(b)
    for (i, a) in flags_args {
        c.set_arg(i, a)
    }
    return c
}
