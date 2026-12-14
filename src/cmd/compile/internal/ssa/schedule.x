// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/schedule.go
module ssa

import cmd.compile.internal.base
import cmd.compile.internal.types
import cmp
import container.heap
import slices
import sort
import unsafe as _

export const SCORE_PHI = 0

export const SCORE_ARG = 1

export const SCORE_INIT_MEM = 2

export const SCORE_READ_TUPLE = 3

export const SCORE_NIL_CHECK = 4

export const SCORE_MEMORY = 5

export const SCORE_READ_FLAGS = 6

export const SCORE_DEFAULT = 7

export const SCORE_FLAGS = 8

export const SCORE_INDUCTION_INC = 9

export const SCORE_CONTROL = 10

export struct ValHeap {
    a: [&Value],
    score: [int8],
    in_block_uses: [boolean],
}

export function (h: ValHeap).len() -> integer {
    return h.a.length()
}

export function (h: ValHeap).swap(i: integer, j: integer) {
    let mutable a = h.a
    (a[i], a[j]) = (a[j], a[i])
}

export function (mutable h: &ValHeap).push(x: any) {
    let v = assert_as<&Value>(x)
    h.a = h.a.appending(v)
}

export function (mutable h: &ValHeap).pop() -> any {
    let old = h.a
    let n = old.length()
    let x = old[n - 1]
    h.a = old[0..<n - 1]
    return x
}

export function (h: ValHeap).less(i: integer, j: integer) -> boolean {
    let mutable x = h.a[i]
    let y = h.a[j]
    let sx = h.score[x.id]
    let sy = h.score[y.id]
    {
        let c = sx - sy
        if c != 0 {
            return c < 0
        }
    }
    let ix = h.in_block_uses[x.id]
    let iy = h.in_block_uses[y.id]
    if ix != iy {
        return ix
    }
    if x.pos != y.pos {
        return x.pos.before(y.pos)
    }
    if x.op != OP_PHI {
        {
            let c = x.args.length() - y.args.length()
            if c != 0 {
                return c > 0
            }
        }
    }
    {
        let c = x.uses - y.uses
        if c != 0 {
            return c > 0
        }
    }
    {
        let c = x.aux_int - y.aux_int
        if c != 0 {
            return c < 0
        }
    }
    {
        let cmp = x.type.compare(y.type)
        if cmp != types::CM_PEQ {
            return cmp == types::CM_PLT
        }
    }
    return x.id < y.id
}

function (op: Op).is_lowered_get_closure_ptr() -> boolean {
    when op is {
        OP_AMD64_LOWERED_GET_CLOSURE_PTR | OP_PPC64_LOWERED_GET_CLOSURE_PTR | OP_ARM_LOWERED_GET_CLOSURE_PTR | OP_ARM64_LOWERED_GET_CLOSURE_PTR | OP386_LOWERED_GET_CLOSURE_PTR | OP_MIPS64_LOWERED_GET_CLOSURE_PTR | OP_LOONG64_LOWERED_GET_CLOSURE_PTR | OP_S390_X_LOWERED_GET_CLOSURE_PTR | OP_MIPS_LOWERED_GET_CLOSURE_PTR | OP_RISCV64_LOWERED_GET_CLOSURE_PTR | OP_WASM_LOWERED_GET_CLOSURE_PTR => {
            return true
        }
    }
    return false
}

// Schedule the Values in each Block. After this phase returns, the
// order of b.Values matters and is the order in which those values
// will appear in the assembly output. For now it generates a
// reasonable valid schedule using a priority queue. TODO(khr):
// schedule smarter.
function schedule(mutable f: &Func) {
    let mutable priq = &ValHeap {}
    let mutable score = f.cache.alloc_int8_slice(f.num_values())
    defer f.cache.free_int8_slice(score)
    let mutable next_mem = f.cache.alloc_value_slice(f.num_values())
    defer f.cache.free_value_slice(next_mem)
    let mutable in_block_uses = f.cache.alloc_bool_slice(f.num_values())
    defer f.cache.free_bool_slice(in_block_uses)
    if f.config.optimize {
        for b in f.blocks {
            for v in b.values {
                for a in v.args {
                    if a.block == b {
                        in_block_uses[a.id] = true
                    }
                }
            }
        }
    }
    priq.in_block_uses = in_block_uses
    for b in f.blocks {
        for v in b.values {
            when {
                v.op.is_lowered_get_closure_ptr() => {
                    if b != f.entry {
                        f.fatalf("LoweredGetClosurePtr appeared outside of entry block, b=%s", b.string())
                    }
                    score[v.id] = SCORE_PHI
                }
                opcode_table[v.op].nil_check => {
                    score[v.id] = SCORE_NIL_CHECK
                }
                v.op == OP_PHI => {
                    score[v.id] = SCORE_PHI
                }
                v.op == OP_ARG_INT_REG or v.op == OP_ARG_FLOAT_REG => {
                    if b != f.entry {
                        f.fatalf("%s appeared outside of entry block, b=%s", v.op, b.string())
                    }
                    score[v.id] = SCORE_PHI
                }
                v.op == OP_ARG or v.op == OP_SP or v.op == OP_SB => {
                    score[v.id] = SCORE_ARG
                }
                v.op == OP_INIT_MEM => {
                    score[v.id] = SCORE_INIT_MEM
                }
                v.type.is_memory() => {
                    score[v.id] = SCORE_MEMORY
                }
                v.op == OP_SELECT0 or v.op == OP_SELECT1 or v.op == OP_SELECT_N => {
                    score[v.id] = SCORE_READ_TUPLE
                }
                v.has_flag_input() => {
                    score[v.id] = SCORE_READ_FLAGS
                }
                v.is_flag_op() => {
                    score[v.id] = SCORE_FLAGS
                }
                v.args.length() == 1 and v.args[0].op == OP_PHI and v.args[0].uses > 1 and b.succs.length() == 1 and b.succs[0].b == v.args[0].block and v.args[0].args[b.succs[0].i] == v => {
                    score[v.id] = SCORE_INDUCTION_INC
                }
                _ => {
                    score[v.id] = SCORE_DEFAULT
                }
            }
        }
        for c in b.control_values() {
            if c.block != b or score[c.id] < SCORE_READ_TUPLE {
                continue
            }
            if score[c.id] == SCORE_READ_TUPLE {
                score[c.args[0].id] = SCORE_CONTROL
                continue
            }
            score[c.id] = SCORE_CONTROL
        }
    }
    priq.score = score
    // An edge represents a scheduling constraint that x must appear before y in the schedule.
    struct Edge {
        x: &Value,
        y: &Value,
    }
    let mutable edges = ([Edge])::with_capacity(64)
    let mutable in_edges = f.cache.alloc_int32_slice(f.num_values())
    defer f.cache.free_int32_slice(in_edges)
    for b in f.blocks {
        edges = edges[..<0]
        for v in b.values {
            if v.op == OP_PHI {
                continue
            }
            for a in v.args {
                if a.block == b {
                    edges = edges.appending(Edge { x: a, y: v })
                }
            }
        }
        for v in b.values {
            if v.op != OP_PHI and v.op != OP_INIT_MEM and v.type.is_memory() {
                next_mem[v.memory_arg().id] = v
            }
        }
        for v in b.values {
            if v.op == OP_PHI or v.type.is_memory() {
                continue
            }
            let w = v.memory_arg()
            if w == nil {
                continue
            }
            {
                let s = next_mem[w.id]
                if s != nil and s.block == b {
                    edges = edges.appending(Edge { x: v, y: s })
                }
            }
        }
        slices::sort_func(edges, function(a: Edge, b: Edge) -> integer {
            return cmp::compare(a.x.id, b.x.id)
        })
        for e in edges {
            in_edges[e.y.id] += 1
        }
        priq.a = priq.a[..<0]
        for v in b.values {
            if in_edges[v.id] == 0 {
                heap::push(priq, v)
            }
        }
        let nv = b.values.length()
        b.values = b.values[..<0]
        while priq.len() > 0 {
            let v = assert_as<&Value>(heap::pop(priq))
            b.values = b.values.appending(v)
            let i = sort::search(edges.length(), function(i: integer) -> boolean {
                return edges[i].x.id >= v.id
            })
            let j = sort::search(edges.length(), function(i: integer) -> boolean {
                return edges[i].x.id > v.id
            })
            for e in edges[i..<j] {
                in_edges[e.y.id] -= 1
                if in_edges[e.y.id] == 0 {
                    heap::push(priq, e.y)
                }
            }
        }
        if b.values.length() != nv {
            f.fatalf("schedule does not include all values in block %s", b)
        }
    }
    for b in f.blocks {
        for v in b.values {
            for (i, a) in v.args {
                while a.op == OP_S_PANCHORED or opcode_table[a.op].nil_check {
                    a = a.args[0]
                    v.set_arg(i, a)
                }
            }
        }
        for (i, c) in b.control_values() {
            while c.op == OP_S_PANCHORED or opcode_table[c.op].nil_check {
                c = c.args[0]
                b.replace_control(i, c)
            }
        }
    }
    for b in f.blocks {
        let mutable i = 0
        for v in b.values {
            if v.op == OP_S_PANCHORED {
                if v.uses != 0 {
                    base::fatalf("SPAnchored still has %d uses", v.uses)
                }
                v.reset_args()
                f.free_value(v)
            } else {
                if opcode_table[v.op].nil_check {
                    if v.uses != 0 {
                        base::fatalf("nilcheck still has %d uses", v.uses)
                    }
                    v.type = types::type_void
                }
                b.values[i] = v
                i += 1
            }
        }
        b.truncate_values(i)
    }
    f.scheduled = true
}

//go:linkname store_order cmd/compile/internal/ssa.storeOrder
// store_order orders values with respect to stores. That is,
// if v transitively depends on store s, v is ordered after s,
// otherwise v is ordered before s.
// Specifically, values are ordered like
// store1
// NilCheck that depends on store1
// other values that depends on store1
// store2
// NilCheck that depends on store2
// other values that depends on store2
// ...
// The order of non-store and non-NilCheck values are undefined
// (not necessarily dependency order). This should be cheaper
// than a full scheduling as done above.
// Note that simple dependency order won't work: there is no
// dependency between NilChecks and values like IsNonNil.
// Auxiliary data structures are passed in as arguments, so
// that they can be allocated in the caller and be reused.
// This function takes care of reset them.
function store_order(values: [&Value], mutable sset: &SparseSet, mutable store_number: [int32]) -> [&Value] {
    if values.length() == 0 {
        return values
    }
    let mutable f = values[0].block.func
    let mutable stores = ([&Value])::with_capacity(64)
    let mutable has_nil_check = false
    sset.clear()
    for v in values {
        if v.type.is_memory() {
            stores = stores.appending(v)
            if v.op == OP_INIT_MEM or v.op == OP_PHI {
                continue
            }
            sset.add(v.memory_arg().id)
        }
        if v.op == OP_NIL_CHECK {
            has_nil_check = true
        }
    }
    if stores.length() == 0 or (not has_nil_check and f.pass.name == "nilcheckelim") {
        return values
    }
    let mutable last: &Value = nil
    for v in stores {
        if not sset.contains(v.id) {
            if last != nil {
                f.fatalf("two stores live simultaneously: %v and %v", v, last)
            }
            last = v
        }
    }
    let mutable count = ([int32])::with_length(3 * (stores.length() + 1))
    sset.clear()
    {
        let mutable n = stores.length()
        let mutable w = last
        while n > 0 {
            store_number[w.id] = (3 * n) as int32
            count[3 * n] += 1
            sset.add(w.id)
            if w.op == OP_INIT_MEM or w.op == OP_PHI {
                if n != 1 {
                    f.fatalf("store order is wrong: there are stores before %v", w)
                }
                break
            }
            w = w.memory_arg()
            n -= 1
        }
    }
    let mutable stack: [&Value] = nil
    for v in values {
        if sset.contains(v.id) {
            continue
        }
        stack = stack.appending(v)
        sset.add(v.id)
        while stack.length() > 0 {
            let w = stack[stack.length() - 1]
            if store_number[w.id] != 0 {
                stack = stack[..<stack.length() - 1]
                continue
            }
            if w.op == OP_PHI {
                store_number[w.id] = 2
                count[2] += 1
                stack = stack[..<stack.length() - 1]
                continue
            }
            let mutable max = 0 as int32
            let mutable argsdone = true
            for a in w.args {
                if a.block != w.block {
                    continue
                }
                if not sset.contains(a.id) {
                    stack = stack.appending(a)
                    sset.add(a.id)
                    argsdone = false
                    break
                }
                if store_number[a.id] / 3 > max {
                    max = store_number[a.id] / 3
                }
            }
            if not argsdone {
                continue
            }
            let mutable n = 3 * max + 2
            if w.op == OP_NIL_CHECK {
                n = 3 * max + 1
            }
            store_number[w.id] = n
            count[n] += 1
            stack = stack[..<stack.length() - 1]
        }
    }
    for i in 0..<count.length() {
        if i == 0 {
            continue
        }
        count[i] += count[i - 1]
    }
    if count[count.length() - 1] != values.length() as int32 {
        f.fatalf("storeOrder: value is missing, total count = %d, values = %v", count[count.length() - 1], values)
    }
    let mutable order = ([&Value])::with_length(values.length())
    for v in values {
        let s = store_number[v.id]
        order[count[s - 1]] = v
        count[s - 1] += 1
    }
    if has_nil_check {
        let mutable start = -1
        for (i, v) in order {
            if v.op == OP_NIL_CHECK {
                if start == -1 {
                    start = i
                }
            } else {
                if start != -1 {
                    slices::sort_func(order[start..<i], value_pos_cmp)
                    start = -1
                }
            }
        }
        if start != -1 {
            slices::sort_func(order[start..], value_pos_cmp)
        }
    }
    return order
}

// Value.is_flag_op reports if v is an OP with the flag type.
function (mutable v: &Value).is_flag_op() -> boolean {
    if v.type.is_flags() or (v.type.is_tuple() and v.type.field_type(1).is_flags()) {
        return true
    }
    when v.op is {
        OP_PPC64_SUBC | OP_PPC64_ADDC | OP_PPC64_SUB_CCONST | OP_PPC64_ADD_CCONST => {
            return true
        }
    }
    return false
}

// Value.has_flag_input reports whether v has a flag value as any of its inputs.
function (v: &Value).has_flag_input() -> boolean {
    for a in v.args {
        if a.is_flag_op() {
            return true
        }
    }
    when v.op is {
        OP_PPC64_SUBE | OP_PPC64_ADDE | OP_PPC64_SUBZ_EZERO | OP_PPC64_ADDZE | OP_PPC64_ADDZ_EZERO => {
            return true
        }
    }
    return false
}

//go:linkname value_pos_cmp cmd/compile/internal/ssa.valuePosCmp
function value_pos_cmp(a: &Value, b: &Value) -> integer {
    if a.pos.before(b.pos) {
        return -1
    }
    if a.pos.after(b.pos) {
        return +1
    }
    return 0
}
