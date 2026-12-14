// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/sccp.go
module ssa

import unsafe as _

const TOP: int8 = 0

const CONSTANT: int8 = 1

const BOTTOM: int8 = 2

struct Lattice {
    tag: int8,
    val: &Value,
}

struct Worklist {
    f: &Func,
    edges: [Edge],
    in_uses: &SparseSet,
    uses: [&Value],
    visited: {Edge: boolean},
    lattice_cells: {&Value: Lattice},
    def_use: {&Value: [&Value]},
    def_block: {&Value: [&Block]},
    visited_block: [boolean],
}

// sccp stands for sparse conditional constant propagation, it propagates constants
// through CFG conditionally and applies constant folding, constant replacement and
// dead code elimination all together.
function sccp(mutable f: &Func) {
    let mutable t = Worklist {}
    t.f = f
    t.edges = ([Edge])::with_length(0)
    t.visited = ({Edge: boolean})::new()
    t.edges = t.edges.appending(Edge { b: f.entry, i: 0 })
    t.def_use = ({&Value: [&Value]})::new()
    t.def_block = ({&Value: [&Block]})::new()
    t.lattice_cells = ({&Value: Lattice})::new()
    t.visited_block = f.cache.alloc_bool_slice(f.num_blocks())
    t.in_uses = f.new_sparse_set(f.num_values())
    defer f.ret_sparse_set(t.in_uses)
    defer f.cache.free_bool_slice(t.visited_block)
    t.build_def_uses()
    loop {
        if t.edges.length() > 0 {
            let edge = t.edges[0]
            t.edges = t.edges[1..]
            {
                let (_, exist) = t.visited[edge]
                if not exist {
                    let dest = edge.b
                    let dest_visited = t.visited_block[dest.id]
                    t.visited[edge] = true
                    t.visited_block[dest.id] = true
                    for val in dest.values {
                        if val.op == OP_PHI or not dest_visited {
                            t.visit_value(val)
                        }
                    }
                    if not dest_visited {
                        t.propagate(dest)
                    }
                }
            }
            continue
        }
        if t.uses.length() > 0 {
            let use = t.uses[0]
            t.uses = t.uses[1..]
            t.in_uses.remove(use.id)
            t.visit_value(use)
            continue
        }
        break
    }
    let (const_cnt, rewire_cnt) = t.replace_const()
    if f.pass.debug > 0 {
        if const_cnt > 0 or rewire_cnt > 0 {
            f.warnl(f.entry.pos, "Phase SCCP for %v : %v constants, %v dce", f.name, const_cnt, rewire_cnt)
        }
    }
}

function equals(a: Lattice, b: Lattice) -> boolean {
    if a == b {
        return true
    }
    if a.tag != b.tag {
        return false
    }
    if a.tag == CONSTANT {
        let v1 = a.val
        let v2 = b.val
        if v1.op == v2.op and v1.aux_int == v2.aux_int {
            return true
        } else {
            return false
        }
    }
    return true
}

//go:linkname possible_const cmd/compile/internal/ssa.possibleConst
// possible_const checks if Value can be folded to const. For those Values that can
// never become constants(e.g. StaticCall), we don't make futile efforts.
function possible_const(val: &Value) -> boolean {
    if is_const(val) {
        return true
    }
    when val.op is {
        OP_COPY => {
            return true
        }
        OP_PHI => {
            return true
        }
        OP_NEG8 | OP_NEG16 | OP_NEG32 | OP_NEG64 | OP_NEG32_F | OP_NEG64_F | OP_COM8 | OP_COM16 | OP_COM32 | OP_COM64 | OP_FLOOR | OP_CEIL | OP_TRUNC | OP_ROUND_TO_EVEN | OP_SQRT | OP_TRUNC16TO8 | OP_TRUNC32TO8 | OP_TRUNC32TO16 | OP_TRUNC64TO8 | OP_TRUNC64TO16 | OP_TRUNC64TO32 | OP_CVT32TO32_F | OP_CVT32TO64_F | OP_CVT64TO32_F | OP_CVT64TO64_F | OP_CVT32_FTO32 | OP_CVT32_FTO64 | OP_CVT64_FTO32 | OP_CVT64_FTO64 | OP_CVT32_FTO64_F | OP_CVT64_FTO32_F | OP_CVT_BOOL_TO_UINT8 | OP_ZERO_EXT8TO16 | OP_ZERO_EXT8TO32 | OP_ZERO_EXT8TO64 | OP_ZERO_EXT16TO32 | OP_ZERO_EXT16TO64 | OP_ZERO_EXT32TO64 | OP_SIGN_EXT8TO16 | OP_SIGN_EXT8TO32 | OP_SIGN_EXT8TO64 | OP_SIGN_EXT16TO32 | OP_SIGN_EXT16TO64 | OP_SIGN_EXT32TO64 | OP_CTZ8 | OP_CTZ16 | OP_CTZ32 | OP_CTZ64 | OP_SLICEMASK | OP_IS_NON_NIL | OP_NOT => {
            return true
        }
        OP_ADD64 | OP_ADD32 | OP_ADD16 | OP_ADD8 | OP_ADD32_F | OP_ADD64_F | OP_SUB64 | OP_SUB32 | OP_SUB16 | OP_SUB8 | OP_SUB32_F | OP_SUB64_F | OP_MUL64 | OP_MUL32 | OP_MUL16 | OP_MUL8 | OP_MUL32_F | OP_MUL64_F | OP_DIV32_F | OP_DIV64_F | OP_DIV8 | OP_DIV16 | OP_DIV32 | OP_DIV64 | OP_DIV8U | OP_DIV16U | OP_DIV32U | OP_DIV64U | OP_MOD8 | OP_MOD16 | OP_MOD32 | OP_MOD64 | OP_MOD8U | OP_MOD16U | OP_MOD32U | OP_MOD64U | OP_EQ64 | OP_EQ32 | OP_EQ16 | OP_EQ8 | OP_EQ32_F | OP_EQ64_F | OP_LESS64 | OP_LESS32 | OP_LESS16 | OP_LESS8 | OP_LESS64_U | OP_LESS32_U | OP_LESS16_U | OP_LESS8_U | OP_LESS32_F | OP_LESS64_F | OP_LEQ64 | OP_LEQ32 | OP_LEQ16 | OP_LEQ8 | OP_LEQ64_U | OP_LEQ32_U | OP_LEQ16_U | OP_LEQ8_U | OP_LEQ32_F | OP_LEQ64_F | OP_EQ_B | OP_NEQ_B | OP_LSH64X64 | OP_RSH64X64 | OP_RSH64_UX64 | OP_LSH32X64 | OP_RSH32X64 | OP_RSH32_UX64 | OP_LSH16X64 | OP_RSH16X64 | OP_RSH16_UX64 | OP_LSH8X64 | OP_RSH8X64 | OP_RSH8_UX64 | OP_IS_IN_BOUNDS | OP_IS_SLICE_IN_BOUNDS | OP_AND8 | OP_AND16 | OP_AND32 | OP_AND64 | OP_OR8 | OP_OR16 | OP_OR32 | OP_OR64 | OP_XOR8 | OP_XOR16 | OP_XOR32 | OP_XOR64 => {
            return true
        }
        _ => {
            return false
        }
    }
}

function (t: &Worklist).get_lattice_cell(val: &Value) -> Lattice {
    if not possible_const(val) {
        return Lattice { tag: BOTTOM, val: nil }
    }
    let (lt, exist) = t.lattice_cells[val]
    if not exist {
        return Lattice { tag: TOP, val: nil }
    }
    return lt
}

//go:linkname is_const cmd/compile/internal/ssa.isConst
function is_const(val: &Value) -> boolean {
    when val.op is {
        OP_CONST64 | OP_CONST32 | OP_CONST16 | OP_CONST8 | OP_CONST_BOOL | OP_CONST32_F | OP_CONST64_F => {
            return true
        }
        _ => {
            return false
        }
    }
}

// Worklist.build_def_uses builds def-use chain for some values early, because once the
// lattice of a value is changed, we need to update lattices of use. But we don't
// need all uses of it, only uses that can become constants would be added into
// re-visit worklist since no matter how many times they are revisited, uses which
// can't become constants lattice remains unchanged, i.e. Bottom.
function (mutable t: &Worklist).build_def_uses() {
    for block in t.f.blocks {
        for val in block.values {
            for arg in val.args {
                if possible_const(arg) and possible_const(val) {
                    if arg == val {
                        continue
                    }
                    {
                        let (_, exist) = t.def_use[arg]
                        if not exist {
                            t.def_use[arg] = ([&Value])::with_capacity(arg.uses)
                        }
                    }
                    t.def_use[arg] = t.def_use[arg].appending(val)
                }
            }
        }
        for ctl in block.control_values() {
            if possible_const(ctl) {
                t.def_block[ctl] = t.def_block[ctl].appending(block)
            }
        }
    }
}

// Worklist.add_uses finds all uses of value and appends them into work list for further process
function (mutable t: &Worklist).add_uses(val: &Value) {
    for use in t.def_use[val] {
        let use_lt = t.get_lattice_cell(use)
        if use_lt.tag == BOTTOM {
            continue
        }
        if not t.in_uses.contains(use.id) {
            t.in_uses.add(use.id)
            t.uses = t.uses.appending(use)
        }
    }
    for block in t.def_block[val] {
        if t.visited_block[block.id] {
            t.propagate(block)
        }
    }
}

// Worklist.meet meets all of phi arguments and computes result lattice
function (mutable t: &Worklist).meet(val: &Value) -> Lattice {
    let mutable optimistic_lt = Lattice { tag: TOP, val: nil }
    {
        let mutable i = 0
        while i < val.args.length() {
            let edge = Edge { b: val.block, i: i }
            {
                let (_, exist) = t.visited[edge]
                if exist {
                    let lt = t.get_lattice_cell(val.args[i])
                    if lt.tag == CONSTANT {
                        if optimistic_lt.tag == TOP {
                            optimistic_lt = lt
                        } else {
                            if not equals(optimistic_lt, lt) {
                                return Lattice { tag: BOTTOM, val: nil }
                            }
                        }
                    } else if lt.tag == BOTTOM {
                        return Lattice { tag: BOTTOM, val: nil }
                    }
                }
            }
            i += 1
        }
    }
    return optimistic_lt
}

//go:linkname compute_lattice cmd/compile/internal/ssa.computeLattice
function compute_lattice(mutable f: &Func, val: &Value, args: [&Value]...) -> Lattice {
    let mutable const_value = f.new_value(val.op, val.type, f.entry, val.pos)
    const_value.add_args(args...)
    let matched = rewrite_valuegeneric(const_value)
    if matched {
        if is_const(const_value) {
            return Lattice { tag: CONSTANT, val: const_value }
        }
    }
    const_value.reset(OP_INVALID)
    return Lattice { tag: BOTTOM, val: nil }
}

function (mutable t: &Worklist).visit_value(val: &Value) {
    if not possible_const(val) {
        return
    }
    let old_lt = t.get_lattice_cell(val)
    if old_lt.tag == BOTTOM {
        return
    }
    defer function() {
        let new_lt = t.get_lattice_cell(val)
        if not equals(new_lt, old_lt) {
            if old_lt.tag > new_lt.tag {
                t.f.fatalf("Must lower lattice\n")
            }
            t.add_uses(val)
        }
    }()
    when val.op is {
        OP_CONST64 | OP_CONST32 | OP_CONST16 | OP_CONST8 | OP_CONST_BOOL | OP_CONST32_F | OP_CONST64_F => {
            t.lattice_cells[val] = Lattice { tag: CONSTANT, val: val }
        }
        OP_COPY => {
            t.lattice_cells[val] = t.get_lattice_cell(val.args[0])
        }
        OP_PHI => {
            t.lattice_cells[val] = t.meet(val)
        }
        OP_NEG8 | OP_NEG16 | OP_NEG32 | OP_NEG64 | OP_NEG32_F | OP_NEG64_F | OP_COM8 | OP_COM16 | OP_COM32 | OP_COM64 | OP_FLOOR | OP_CEIL | OP_TRUNC | OP_ROUND_TO_EVEN | OP_SQRT | OP_TRUNC16TO8 | OP_TRUNC32TO8 | OP_TRUNC32TO16 | OP_TRUNC64TO8 | OP_TRUNC64TO16 | OP_TRUNC64TO32 | OP_CVT32TO32_F | OP_CVT32TO64_F | OP_CVT64TO32_F | OP_CVT64TO64_F | OP_CVT32_FTO32 | OP_CVT32_FTO64 | OP_CVT64_FTO32 | OP_CVT64_FTO64 | OP_CVT32_FTO64_F | OP_CVT64_FTO32_F | OP_CVT_BOOL_TO_UINT8 | OP_ZERO_EXT8TO16 | OP_ZERO_EXT8TO32 | OP_ZERO_EXT8TO64 | OP_ZERO_EXT16TO32 | OP_ZERO_EXT16TO64 | OP_ZERO_EXT32TO64 | OP_SIGN_EXT8TO16 | OP_SIGN_EXT8TO32 | OP_SIGN_EXT8TO64 | OP_SIGN_EXT16TO32 | OP_SIGN_EXT16TO64 | OP_SIGN_EXT32TO64 | OP_CTZ8 | OP_CTZ16 | OP_CTZ32 | OP_CTZ64 | OP_SLICEMASK | OP_IS_NON_NIL | OP_NOT => {
            let lt1 = t.get_lattice_cell(val.args[0])
            if lt1.tag == CONSTANT {
                t.lattice_cells[val] = compute_lattice(t.f, val, lt1.val)
            } else {
                t.lattice_cells[val] = Lattice { tag: lt1.tag, val: nil }
            }
        }
        OP_ADD64 | OP_ADD32 | OP_ADD16 | OP_ADD8 | OP_ADD32_F | OP_ADD64_F | OP_SUB64 | OP_SUB32 | OP_SUB16 | OP_SUB8 | OP_SUB32_F | OP_SUB64_F | OP_MUL64 | OP_MUL32 | OP_MUL16 | OP_MUL8 | OP_MUL32_F | OP_MUL64_F | OP_DIV32_F | OP_DIV64_F | OP_DIV8 | OP_DIV16 | OP_DIV32 | OP_DIV64 | OP_DIV8U | OP_DIV16U | OP_DIV32U | OP_DIV64U | OP_MOD8 | OP_MOD16 | OP_MOD32 | OP_MOD64 | OP_MOD8U | OP_MOD16U | OP_MOD32U | OP_MOD64U | OP_EQ64 | OP_EQ32 | OP_EQ16 | OP_EQ8 | OP_EQ32_F | OP_EQ64_F | OP_LESS64 | OP_LESS32 | OP_LESS16 | OP_LESS8 | OP_LESS64_U | OP_LESS32_U | OP_LESS16_U | OP_LESS8_U | OP_LESS32_F | OP_LESS64_F | OP_LEQ64 | OP_LEQ32 | OP_LEQ16 | OP_LEQ8 | OP_LEQ64_U | OP_LEQ32_U | OP_LEQ16_U | OP_LEQ8_U | OP_LEQ32_F | OP_LEQ64_F | OP_EQ_B | OP_NEQ_B | OP_LSH64X64 | OP_RSH64X64 | OP_RSH64_UX64 | OP_LSH32X64 | OP_RSH32X64 | OP_RSH32_UX64 | OP_LSH16X64 | OP_RSH16X64 | OP_RSH16_UX64 | OP_LSH8X64 | OP_RSH8X64 | OP_RSH8_UX64 | OP_IS_IN_BOUNDS | OP_IS_SLICE_IN_BOUNDS | OP_AND8 | OP_AND16 | OP_AND32 | OP_AND64 | OP_OR8 | OP_OR16 | OP_OR32 | OP_OR64 | OP_XOR8 | OP_XOR16 | OP_XOR32 | OP_XOR64 => {
            let lt1 = t.get_lattice_cell(val.args[0])
            let lt2 = t.get_lattice_cell(val.args[1])
            if lt1.tag == CONSTANT and lt2.tag == CONSTANT {
                t.lattice_cells[val] = compute_lattice(t.f, val, lt1.val, lt2.val)
            } else {
                if lt1.tag == BOTTOM or lt2.tag == BOTTOM {
                    t.lattice_cells[val] = Lattice { tag: BOTTOM, val: nil }
                } else {
                    t.lattice_cells[val] = Lattice { tag: TOP, val: nil }
                }
            }
        }
        _ => {
        }
    }
}

// Worklist.propagate propagates constants facts through CFG. If the block has single successor,
// add the successor anyway. If the block has multiple successors, only add the
// branch destination corresponding to lattice value of condition value.
function (mutable t: &Worklist).propagate(mutable block: &Block) {
    when block.kind is {
        BLOCK_EXIT | BLOCK_RET | BLOCK_RET_JMP | BLOCK_INVALID => {
            break
        }
        BLOCK_DEFER => {
            t.edges = t.edges.extend(block.succs)
        }
        BLOCK_FIRST => {
            t.edges = t.edges.appending(block.succs[0])
        }
        BLOCK_PLAIN => {
            t.edges = t.edges.appending(block.succs[0])
        }
        BLOCK_IF | BLOCK_JUMP_TABLE => {
            let cond = block.control_values()[0]
            let cond_lattice = t.get_lattice_cell(cond)
            if cond_lattice.tag == BOTTOM {
                t.edges = t.edges.extend(block.succs)
            } else if cond_lattice.tag == CONSTANT {
                let mutable branch_idx: int64 = 0
                if block.kind == BLOCK_IF {
                    branch_idx = 1 - cond_lattice.val.aux_int
                } else {
                    branch_idx = cond_lattice.val.aux_int
                    if branch_idx < 0 or branch_idx >= block.succs.length() as int64 {
                        break
                    }
                }
                t.edges = t.edges.appending(block.succs[branch_idx])
            }
        }
        _ => {
            t.f.fatalf("All kind of block should be processed above.")
        }
    }
}

//go:linkname rewire_successor cmd/compile/internal/ssa.rewireSuccessor
// rewire_successor rewires corresponding successors according to constant value
// discovered by previous analysis. As the result, some successors become unreachable
// and thus can be removed in further deadcode phase
function rewire_successor(mutable block: &Block, const_val: &Value) -> boolean {
    when block.kind is {
        BLOCK_IF => {
            block.remove_edge(const_val.aux_int as integer)
            block.kind = BLOCK_PLAIN
            block.likely = BRANCH_UNKNOWN
            block.reset_controls()
            return true
        }
        BLOCK_JUMP_TABLE => {
            let idx = const_val.aux_int as integer
            if idx < 0 or idx >= block.succs.length() {
                return false
            }
            block.swap_successors_by_idx(0, idx)
            while block.succs.length() > 1 {
                block.remove_edge(1)
            }
            block.kind = BLOCK_PLAIN
            block.likely = BRANCH_UNKNOWN
            block.reset_controls()
            return true
        }
        _ => {
            return false
        }
    }
}

// Worklist.replace_const will replace non-constant values that have been proven by sccp
// to be constants.
function (mutable t: &Worklist).replace_const() -> (integer, integer) {
    let mutable const_cnt = 0
    let mutable rewire_cnt = 0
    for (val, lt) in t.lattice_cells {
        if lt.tag == CONSTANT {
            if not is_const(val) {
                if t.f.pass.debug > 0 {
                    t.f.warnl(val.pos, "Replace %v with %v", val.long_string(), lt.val.long_string())
                }
                val.reset(lt.val.op)
                val.aux_int = lt.val.aux_int
                const_cnt += 1
            }
            let ctrl_block = t.def_block[val]
            for block in ctrl_block {
                if rewire_successor(block, lt.val) {
                    rewire_cnt += 1
                    if t.f.pass.debug > 0 {
                        t.f.warnl(block.pos, "Rewire %v %v successors", block.kind, block)
                    }
                }
            }
        }
    }
    return (const_cnt, rewire_cnt)
}
