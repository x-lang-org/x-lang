// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/cse.go
module ssa

import cmd.compile.internal.types
import cmd.internal.src
import cmp
import fmt
import slices
import unsafe as _

// cse does common-subexpression elimination on the Function.
// Values are just relinked, nothing is deleted. A subsequent deadcode
// pass is required to actually remove duplicate expressions.
function cse(mutable f: &Func) {
    let mutable a = f.cache.alloc_value_slice(f.num_values())
    defer function() {
        f.cache.free_value_slice(a)
    }()
    a = a[..<0]
    let o = f.cache.alloc_int32_slice(f.num_values())
    defer function() {
        f.cache.free_int32_slice(o)
    }()
    if f.auxmap == nil {
        f.auxmap = Auxmap::new()
    }
    for b in f.blocks {
        for v in b.values {
            if v.type.is_memory() {
                continue
            }
            if f.auxmap[v.aux] == 0 {
                f.auxmap[v.aux] = (f.auxmap.length() as int32) + 1
            }
            a = a.appending(v)
        }
    }
    let mutable partition = partition_values(a, f.auxmap)
    let mutable value_eq_class = f.cache.alloc_id_slice(f.num_values())
    defer f.cache.free_id_slice(value_eq_class)
    for b in f.blocks {
        for v in b.values {
            value_eq_class[v.id] = -v.id
        }
    }
    let mutable p_num: ID = 1
    for e in partition {
        if f.pass.debug > 1 and e.length() > 500 {
            fmt::printf("CSE.large partition (%d): ", e.length())
            {
                let mutable j = 0
                while j < 3 {
                    fmt::printf("%s ", e[j].long_string())
                    j += 1
                }
            }
            fmt::println()
        }
        for v in e {
            value_eq_class[v.id] = p_num
        }
        if f.pass.debug > 2 and e.length() > 1 {
            fmt::printf("CSE.partition #%d:", p_num)
            for v in e {
                fmt::printf(" %s", v.string())
            }
            fmt::printf("\n")
        }
        p_num += 1
    }
    let mem_table = f.cache.alloc_int32_slice(f.num_values())
    defer f.cache.free_int32_slice(mem_table)
    let mutable split_points: [integer] = nil
    loop {
        let mutable changed = false
        {
            let mutable i = 0
            while i < partition.length() {
                let e = partition[i]
                if opcode_table[e[0].op].commutative {
                    for v in e {
                        if value_eq_class[v.args[0].id] > value_eq_class[v.args[1].id] {
                            (v.args[0], v.args[1]) = (v.args[1], v.args[0])
                        }
                    }
                }
                slices::sort_func(e, function(v: &Value, w: &Value) -> integer {
                    let (_, idx_mem, _, _) = is_mem_user(v)
                    for (i, a) in v.args {
                        let mutable a_id: ID = 0
                        let mutable b_id: ID = 0
                        if i != idx_mem {
                            let b = w.args[i]
                            a_id = a.id
                            b_id = b.id
                        } else {
                            (a_id, _) = get_effective_memory_arg(mem_table, v)
                            (b_id, _) = get_effective_memory_arg(mem_table, w)
                        }
                        if value_eq_class[a_id] < value_eq_class[b_id] {
                            return -1
                        }
                        if value_eq_class[a_id] > value_eq_class[b_id] {
                            return +1
                        }
                    }
                    return 0
                })
                split_points = split_points[..<0].appending(0)
                {
                    let mutable j = 1
                    while j < e.length() {
                        let v = e[j - 1]
                        let w = e[j]
                        let mutable eq_args = true
                        let (_, idx_mem, _, _) = is_mem_user(v)
                        for (k, a) in v.args {
                            if v.op == OP_LOCAL_ADDR and k == 1 {
                                continue
                            }
                            let mutable a_id: ID = 0
                            let mutable b_id: ID = 0
                            if k != idx_mem {
                                let b = w.args[k]
                                a_id = a.id
                                b_id = b.id
                            } else {
                                (a_id, _) = get_effective_memory_arg(mem_table, v)
                                (b_id, _) = get_effective_memory_arg(mem_table, w)
                            }
                            if value_eq_class[a_id] != value_eq_class[b_id] {
                                eq_args = false
                                break
                            }
                        }
                        if not eq_args {
                            split_points = split_points.appending(j)
                        }
                        j += 1
                    }
                }
                if split_points.length() == 1 {
                    i += 1
                    continue
                }
                partition[i] = partition[partition.length() - 1]
                partition = partition[..<partition.length() - 1]
                i -= 1
                split_points = split_points.appending(e.length())
                {
                    let mutable j = 0
                    while j < split_points.length() - 1 {
                        let f = e[split_points[j]..<split_points[j + 1]]
                        if f.length() == 1 {
                            value_eq_class[f[0].id] = -f[0].id
                            j += 1
                            continue
                        }
                        for v in f {
                            value_eq_class[v.id] = p_num
                        }
                        p_num += 1
                        partition = partition.appending(f)
                        j += 1
                    }
                }
                changed = true
                i += 1
            }
        }
        if not changed {
            break
        }
    }
    let sdom = f.sdom()
    let mutable rewrite = f.cache.alloc_value_slice(f.num_values())
    defer f.cache.free_value_slice(rewrite)
    for e in partition {
        slices::sort_func(e, function(v: &Value, w: &Value) -> integer {
            {
                let c = cmp::compare(sdom.domorder(v.block), sdom.domorder(w.block))
                if c != 0 {
                    return c
                }
            }
            {
                let (_, _, _, ok) = is_mem_user(v)
                if ok {
                    let (_, v_skips) = get_effective_memory_arg(mem_table, v)
                    let (_, w_skips) = get_effective_memory_arg(mem_table, w)
                    {
                        let c = cmp::compare(v_skips, w_skips)
                        if c != 0 {
                            return c
                        }
                    }
                }
            }
            if v.op == OP_LOCAL_ADDR {
                let mutable vm = v.args[1]
                let mutable wm = w.args[1]
                if vm == wm {
                    return 0
                }
                if vm.block != v.block {
                    return -1
                }
                if wm.block != w.block {
                    return +1
                }
                let vs = store_ordering(vm, o)
                let ws = store_ordering(wm, o)
                if vs <= 0 {
                    f.fatalf("unable to determine the order of %s", vm.long_string())
                }
                if ws <= 0 {
                    f.fatalf("unable to determine the order of %s", wm.long_string())
                }
                return cmp::compare(vs, ws)
            }
            let v_stmt = v.pos.is_stmt() == src::POS_IS_STMT
            let w_stmt = w.pos.is_stmt() == src::POS_IS_STMT
            if v_stmt != w_stmt {
                if v_stmt {
                    return -1
                }
                return +1
            }
            return 0
        })
        {
            let mutable i = 0
            while i < e.length() - 1 {
                let v = e[i]
                if v == nil {
                    i += 1
                    continue
                }
                e[i] = nil
                {
                    let mutable j = i + 1
                    while j < e.length() {
                        let w = e[j]
                        if w == nil {
                            j += 1
                            continue
                        }
                        if sdom.is_ancestor_eq(v.block, w.block) {
                            rewrite[w.id] = v
                            e[j] = nil
                        } else {
                            break
                        }
                        j += 1
                    }
                }
                i += 1
            }
        }
    }
    let mutable rewrites = 0 as int64
    for b in f.blocks {
        for v in b.values {
            for (i, w) in v.args {
                {
                    let x = rewrite[w.id]
                    if x != nil {
                        if w.pos.is_stmt() == src::POS_IS_STMT and w.op != OP_NIL_CHECK {
                            if w.block == v.block and w.pos.line() == v.pos.line() {
                                v.pos = v.pos.with_is_stmt()
                                w.pos = w.pos.with_not_stmt()
                            }
                        }
                        v.set_arg(i, x)
                        rewrites += 1
                    }
                }
            }
        }
        for (i, v) in b.control_values() {
            {
                let x = rewrite[v.id]
                if x != nil {
                    if v.op == OP_NIL_CHECK {
                        continue
                    }
                    b.replace_control(i, x)
                }
            }
        }
    }
    if f.pass.stats > 0 {
        f.log_stat("CSE REWRITES", rewrites)
    }
}

//go:linkname store_ordering cmd/compile/internal/ssa.storeOrdering
// store_ordering computes the order for stores by iterate over the store
// chain, assigns a score to each store. The scores only make sense for
// stores within the same block, and the first store by store order has
// the lowest score. The cache was used to ensure only compute once.
function store_ordering(v: &Value, mutable cache: [int32]) -> int32 {
    const MIN_SCORE: int32 = 1
    let mutable score = MIN_SCORE
    let mutable w = v
    loop {
        {
            let s = cache[w.id]
            if s >= MIN_SCORE {
                score += s
                break
            }
        }
        if w.op == OP_PHI or w.op == OP_INIT_MEM {
            break
        }
        let a = w.memory_arg()
        if a.block != w.block {
            break
        }
        w = a
        score += 1
    }
    w = v
    while cache[w.id] == 0 {
        cache[w.id] = score
        if score == MIN_SCORE {
            break
        }
        w = w.memory_arg()
        score -= 1
    }
    return cache[v.id]
}

// An eqclass approximates an equivalence class. During the
// algorithm it may represent the union of several of the
// final equivalence classes.
type Eqclass = [&Value]

//go:linkname partition_values cmd/compile/internal/ssa.partitionValues
// partition_values partitions the values into equivalence classes
// based on having all the following features match:
// - opcode
// - type
// - auxint
// - aux
// - nargs
// - block # if a phi op
// - first two arg's opcodes and auxint
// - NOT first two arg's aux; that can break CSE.
// partitionValues returns a list of equivalence classes, each
// being a sorted by ID list of *Values. The eqclass slices are
// backed by the same storage as the input slice.
// Equivalence classes of size 1 are ignored.
function partition_values(mutable a: [&Value], aux_i_ds: Auxmap) -> [Eqclass] {
    slices::sort_func(a, function(v: &Value, w: &Value) -> integer {
        when cmp_val(v, w, aux_i_ds) is {
            types::CM_PLT => {
                return -1
            }
            types::CM_PGT => {
                return +1
            }
            _ => {
                return cmp::compare(v.id, w.id)
            }
        }
    })
    let mutable partition: [Eqclass] = nil
    while a.length() > 0 {
        let v = a[0]
        let mutable j = 1
        while j < a.length() {
            let w = a[j]
            if cmp_val(v, w, aux_i_ds) != types::CM_PEQ {
                break
            }
            j += 1
        }
        if j > 1 {
            partition = partition.appending(a[..<j])
        }
        a = a[j..]
    }
    return partition
}

//go:linkname lt2_cmp cmd/compile/internal/ssa.lt2Cmp
function lt2_cmp(is_lt: boolean) -> types::Cmp {
    if is_lt {
        return types::CM_PLT
    }
    return types::CM_PGT
}

type Auxmap = {Aux: int32}

//go:linkname cmp_val cmd/compile/internal/ssa.cmpVal
function cmp_val(mutable v: &Value, w: &Value, aux_i_ds: Auxmap) -> types::Cmp {
    if v.op != w.op {
        return lt2_cmp(v.op < w.op)
    }
    if v.aux_int != w.aux_int {
        return lt2_cmp(v.aux_int < w.aux_int)
    }
    if v.args.length() != w.args.length() {
        return lt2_cmp(v.args.length() < w.args.length())
    }
    if v.op == OP_PHI and v.block != w.block {
        return lt2_cmp(v.block.id < w.block.id)
    }
    if v.type.is_memory() {
        return lt2_cmp(v.id < w.id)
    }
    if v.op != OP_SELECT0 and v.op != OP_SELECT1 and v.op != OP_SELECT_N {
        {
            let tc = v.type.compare(w.type)
            if tc != types::CM_PEQ {
                return tc
            }
        }
    }
    if v.aux != w.aux {
        if v.aux == nil {
            return types::CM_PLT
        }
        if w.aux == nil {
            return types::CM_PGT
        }
        return lt2_cmp(aux_i_ds[v.aux] < aux_i_ds[w.aux])
    }
    return types::CM_PEQ
}

//go:linkname is_mem_user cmd/compile/internal/ssa.isMemUser
// Query if the given instruction only uses "memory" argument and we may try to skip some memory "defs" if they do not alias with its address.
// Return index of pointer argument, index of "memory" argument, the access width and true on such instructions, otherwise return (-1, -1, 0, false).
function is_mem_user(mutable v: &Value) -> (integer, integer, int64, boolean) {
    when v.op is {
        OP_LOAD => {
            return (0, 1, v.type.size(), true)
        }
        OP_NIL_CHECK => {
            return (0, 1, 0, true)
        }
        _ => {
            return (-1, -1, 0, false)
        }
    }
}

//go:linkname is_mem_def cmd/compile/internal/ssa.isMemDef
// Query if the given "memory"-defining instruction's memory destination can be analyzed for aliasing with a memory "user" instructions.
// Return index of pointer argument, index of "memory" argument, the access width and true on such instructions, otherwise return (-1, -1, 0, false).
// If the access width is 0, the pointer index may be -1 (no pointer operand is needed).
function is_mem_def(v: &Value) -> (integer, integer, int64, boolean) {
    when v.op is {
        OP_STORE => {
            return (0, 2, aux_to_type(v.aux).size(), true)
        }
        OP_VAR_DEF => {
            return (-1, 0, 0, true)
        }
        OP_ZERO => {
            return (0, 1, v.aux_int, true)
        }
        _ => {
            return (-1, -1, 0, false)
        }
    }
}

// Mem table keeps memTableSkipBits lower bits to store the number of skips of "memory" operand
// and the rest to store the ID of the destination "memory"-producing instruction.
const MEM_TABLE_SKIP_BITS = 8

// The maximum ID value we are able to store in the memTable, otherwise fall back to v.ID
const MAX_ID = ((1 << (31 - MEM_TABLE_SKIP_BITS)) as ID) - 1

//go:linkname get_effective_memory_arg cmd/compile/internal/ssa.getEffectiveMemoryArg
// Return the first possibly-aliased store along the memory chain starting at v's memory argument and the number of not-aliased stores skipped.
function get_effective_memory_arg(mutable mem_table: [int32], mutable v: &Value) -> (ID, uint32) {
    {
        let code = mem_table[v.id] as uint32
        if code != 0 {
            return ((code >> MEM_TABLE_SKIP_BITS) as ID, code & ((1 << MEM_TABLE_SKIP_BITS) - 1))
        }
    }
    {
        let (idx_ptr, idx_mem, width, ok) = is_mem_user(v)
        if ok {
            let mutable mem_id = v.args[idx_mem].id
            if mem_id > MAX_ID {
                return (mem_id, 0)
            }
            let (mem, mutable skips) = skip_disjoint_mem_defs(v, idx_ptr, idx_mem, width)
            if mem.id <= MAX_ID {
                mem_id = mem.id
            } else {
                skips = 0
            }
            mem_table[v.id] = ((mem_id << MEM_TABLE_SKIP_BITS) as int32) | (skips as int32)
            return (mem_id, skips)
        } else {
            v.block.func.fatalf("expected memory user instruction: %v", v.long_string())
        }
    }
    return (0, 0)
}

//go:linkname skip_disjoint_mem_defs cmd/compile/internal/ssa.skipDisjointMemDefs
// Find a memory def that's not trivially disjoint with the user instruction, count the number
// of "skips" along the path. Return the corresponding memory def's value and the number of skips.
function skip_disjoint_mem_defs(user: &Value, idx_user_ptr: integer, idx_user_mem: integer, use_width: int64) -> (&Value, uint32) {
    let use_ptr = user.args[idx_user_ptr]
    let mutable mem = user.args[idx_user_mem]
    const MAX_SKIPS = (1 << MEM_TABLE_SKIP_BITS) - 1
    let mutable skips: uint32 = 0
    {
        skips = 0
        while skips < MAX_SKIPS {
            {
                let (idx_ptr, idx_mem, width, ok) = is_mem_def(mem)
                if ok {
                    if mem.args[idx_mem].uses > 50 {
                        break
                    }
                    if width == 0 {
                        mem = mem.args[idx_mem]
                        skips += 1
                        continue
                    }
                    let def_ptr = mem.args[idx_ptr]
                    if disjoint(def_ptr, width, use_ptr, use_width) {
                        mem = mem.args[idx_mem]
                        skips += 1
                        continue
                    }
                }
            }
            break
            skips += 1
        }
    }
    return (mem, skips)
}
