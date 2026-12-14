// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Register allocation.
//
// We use a version of a linear scan register allocator. We treat the
// whole function as a single long basic block and run through
// it using a greedy register allocator. Then all merge edges
// (those targeting a block with len(Preds)>1) are processed to
// shuffle data into the place that the target of the edge expects.
//
// The greedy allocator moves values into registers just before they
// are used, spills registers only when necessary, and spills the
// value whose next use is farthest in the future.
//
// The register allocator requires that a block is not scheduled until
// at least one of its predecessors have been scheduled. The most recent
// such predecessor provides the starting register state for a block.
//
// It also requires that there are no critical edges (critical =
// comes from a block with >1 successor and goes to a block with >1
// predecessor).  This makes it easy to add fixup code on merge edges -
// the source of a merge edge has only one successor, so we can add
// fixup code to the end of that block.
// Spilling
//
// During the normal course of the allocator, we might throw a still-live
// value out of all registers. When that value is subsequently used, we must
// load it from a slot on the stack. We must also issue an instruction to
// initialize that stack location with a copy of v.
//
// pre-regalloc:
//   (1) v = Op ...
//   (2) x = Op ...
//   (3) ... = Op v ...
//
// post-regalloc:
//   (1) v = Op ...    : AX // computes v, store result in AX
//       s = StoreReg v     // spill v to a stack slot
//   (2) x = Op ...    : AX // some other op uses AX
//       c = LoadReg s : CX // restore v from stack slot
//   (3) ... = Op c ...     // use the restored value
//
// Allocation occurs normally until we reach (3) and we realize we have
// a use of v and it isn't in any register. At that point, we allocate
// a spill (a StoreReg) for v. We can't determine the correct place for
// the spill at this point, so we allocate the spill as blockless initially.
// The restore is then generated to load v back into a register so it can
// be used. Subsequent uses of v will use the restored value c instead.
//
// What remains is the question of where to schedule the spill.
// During allocation, we keep track of the dominator of all restores of v.
// The spill of v must dominate that block. The spill must also be issued at
// a point where v is still in a register.
//
// To find the right place, start at b, the block which dominates all restores.
//  - If b is v.Block, then issue the spill right after v.
//    It is known to be in a register at that point, and dominates any restores.
//  - Otherwise, if v is in a register at the start of b,
//    put the spill of v at the start of b.
//  - Otherwise, set b = immediate dominator of b, and repeat.
//
// Phi values are special, as always. We define two kinds of phis, those
// where the merge happens in a register (a "register" phi) and those where
// the merge happens in a stack location (a "stack" phi).
//
// A register phi must have the phi and all of its inputs allocated to the
// same register. Register phis are spilled similarly to regular ops.
//
// A stack phi must have the phi and all of its inputs allocated to the same
// stack location. Stack phis start out life already spilled - each phi
// input must be a store (using StoreReg) at the end of the corresponding
// predecessor block.
//     b1: y = ... : AX        b2: z = ... : BX
//         y2 = StoreReg y         z2 = StoreReg z
//         goto b3                 goto b3
//     b3: x = phi(y2, z2)
// The stack allocator knows that StoreReg args of stack-allocated phis
// must be allocated to the same stack slot as the phi that uses them.
// x is now a spilled value and a restore must appear before its first use.
// TODO
// Use an affinity graph to mark two values which should use the
// same register. This affinity graph will be used to prefer certain
// registers for allocation. This affinity helps eliminate moves that
// are required for phi implementations and helps generate allocations
// for 2-register architectures.
// Note: regalloc generates a not-quite-SSA output. If we have:
//
//             b1: x = ... : AX
//                 x2 = StoreReg x
//                 ... AX gets reused for something else ...
//                 if ... goto b3 else b4
//
//   b3: x3 = LoadReg x2 : BX       b4: x4 = LoadReg x2 : CX
//       ... use x3 ...                 ... use x4 ...
//
//             b2: ... use x3 ...
//
// If b3 is the primary predecessor of b2, then we use x3 in b2 and
// add a x4:CX->BX copy at the end of b4.
// But the definition of x3 doesn't dominate b2.  We should really
// insert an extra phi at the start of b2 (x5=phi(x3,x4):BX) to keep
// SSA form. For now, we ignore this problem as remaining in strict
// SSA form isn't needed after regalloc. We'll just leave the use
// of x3 not dominated by the definition of x3, and the CX->BX copy
// will have no use (so don't run deadcode after regalloc!).
// TODO: maybe we should introduce these extra phis?

// Translated from go1.27.5 src/cmd/compile/internal/ssa/regalloc.go
module ssa

import cmd.compile.internal.base
import cmd.compile.internal.ir
import cmd.compile.internal.types
import cmd.internal.src
import cmd.internal.sys
import cmp
import fmt
import internal.buildcfg
import math
import math.bits
import slices
import unsafe

const MOVE_SPILLS = 0

const LOG_SPILLS = 1

const REG_DEBUG = 2

const STACK_DEBUG = 3

const LIKELY_DISTANCE = 1

const NORMAL_DISTANCE = 10

const UNLIKELY_DISTANCE = 100

// regalloc performs register allocation on f. It sets f.RegAlloc
// to the resulting allocation.
function regalloc(f: &Func) {
    let mutable s = RegAllocState {}
    s.init(f)
    s.regalloc(f)
    s.close()
}

type Register_inner = uint8

const NO_REGISTER: Register_inner = 255

//go:linkname no_registers cmd/compile/internal/ssa.noRegisters
// For bulk initializing
let no_registers: [Register_inner; 32] = ([Register_inner; 32]) { NO_REGISTER, NO_REGISTER, NO_REGISTER, NO_REGISTER, NO_REGISTER, NO_REGISTER, NO_REGISTER, NO_REGISTER, NO_REGISTER, NO_REGISTER, NO_REGISTER, NO_REGISTER, NO_REGISTER, NO_REGISTER, NO_REGISTER, NO_REGISTER, NO_REGISTER, NO_REGISTER, NO_REGISTER, NO_REGISTER, NO_REGISTER, NO_REGISTER, NO_REGISTER, NO_REGISTER, NO_REGISTER, NO_REGISTER, NO_REGISTER, NO_REGISTER, NO_REGISTER, NO_REGISTER, NO_REGISTER, NO_REGISTER }

// A regMask encodes a set of machine registers.
struct RegMask {
    v1: uint64,
    v2: uint64,
}

function (r: RegMask).intersect(s: RegMask) -> RegMask {
    return RegMask { v1: r.v1 & s.v1, v2: r.v2 & s.v2 }
}

function (r: RegMask).union(s: RegMask) -> RegMask {
    return RegMask { v1: r.v1 | s.v1, v2: r.v2 | s.v2 }
}

function (r: RegMask).minus(s: RegMask) -> RegMask {
    return RegMask { v1: r.v1 & ~s.v1, v2: r.v2 & ~s.v2 }
}

function (r: RegMask).empty() -> boolean {
    return r.v1 == 0 and r.v2 == 0
}

function (r: RegMask).pick_reg() -> Register_inner {
    if r.empty() {
        panic("can't pick a register from an empty set")
    }
    if r.v1 != 0 {
        return bits::trailing_zeros64(r.v1) as Register_inner
    }
    return (bits::trailing_zeros64(r.v2) + 64) as Register_inner
}

//go:linkname reg_mask_at cmd/compile/internal/ssa.regMaskAt
function reg_mask_at(i: Register_inner) -> RegMask {
    if i < 64 {
        return RegMask { v1: 1 << i }
    }
    return RegMask { v2: 1 << (i - 64) }
}

function (r: RegMask).add_reg(i: Register_inner) -> RegMask {
    if i < 64 {
        return RegMask { v1: r.v1 | (1 << i), v2: r.v2 }
    }
    return RegMask { v1: r.v1, v2: r.v2 | (1 << (i - 64)) }
}

function (r: RegMask).remove_reg(i: Register_inner) -> RegMask {
    if i < 64 {
        return RegMask { v1: r.v1 & ~(1 << i), v2: r.v2 }
    }
    return RegMask { v1: r.v1, v2: r.v2 & ~(1 << (i - 64)) }
}

function (r: RegMask).has_reg(i: Register_inner) -> boolean {
    if i < 64 {
        return (r.v1 >> i) & 1 != 0
    }
    return (r.v2 >> (i - 64)) & 1 != 0
}

export function (mutable m: RegMask).string() -> string {
    let mutable s = ""
    {
        let mutable r = 0 as Register_inner
        while not m.empty() {
            if not m.has_reg(r) {
                r += 1
                continue
            }
            m = m.remove_reg(r)
            if s != "" {
                s += " "
            }
            s += fmt::sprintf("r%d", r)
            r += 1
        }
    }
    return s
}

export function (mutable s: &RegAllocState).reg_mask_string(mutable m: RegMask) -> string {
    let mutable str = ""
    {
        let mutable r = 0 as Register_inner
        while not m.empty() {
            if not m.has_reg(r) {
                r += 1
                continue
            }
            m = m.remove_reg(r)
            if str != "" {
                str += " "
            }
            str += s.registers[r].string()
            r += 1
        }
    }
    return str
}

//go:linkname count_regs cmd/compile/internal/ssa.countRegs
// count_regs returns the number of set bits in the register mask.
function count_regs(r: RegMask) -> integer {
    return bits::ones_count64(r.v1) + bits::ones_count64(r.v2)
}

// RegAllocState.pick_reg picks a register from the register mask.
function (s: &RegAllocState).pick_reg(mutable rm: RegMask) -> Register_inner {
    if s.f.config.ctxt_field.arch.arch == sys::arch_riscv64 {
        let riscv64_compressed_mask = rm.intersect(RegMask { v1: 0x0000ff000000ff00 })
        if not riscv64_compressed_mask.empty() {
            rm = riscv64_compressed_mask
        }
    }
    return rm.pick_reg()
}

struct Use {
    dist: int32,
    pos: src::XPos,
    next: &Use,
}

// A valState records the register allocation state for a (pre-regalloc) value.
struct ValState {
    regs: RegMask,
    uses: &Use,
    spill: &Value,
    restore_min: int32,
    restore_max: int32,
    need_reg: boolean,
    rematerializeable: boolean,
}

struct RegState {
    v: &Value,
    c: &Value,
}

struct RegAllocState {
    f: &Func,
    sdom: SparseTree,
    registers: [Register],
    num_regs: Register_inner,
    export sp_reg: Register_inner,
    export sb_reg: Register_inner,
    export g_reg: Register_inner,
    export zero_int_reg: Register_inner,
    allocatable: RegMask,
    live: [[LiveInfo]],
    desired: [DesiredState],
    values: [ValState],
    sp: ID,
    sb: ID,
    orig: [&Value],
    regs: [RegState],
    nospill: RegMask,
    used: RegMask,
    used_since_block_start: RegMask,
    tmpused: RegMask,
    cur_block: &Block,
    free_use_records: &Use,
    end_regs: [[EndReg]],
    start_regs: [[StartReg]],
    start_regs_mask: RegMask,
    spill_live: [[ID]],
    copies: {&Value: boolean},
    loopnest: &Loopnest,
    visit_order: [&Block],
    block_order: [int32],
    do_clobber: boolean,
    next_call: [int32],
    cur_idx: integer,
}

struct EndReg {
    r: Register_inner,
    v: &Value,
    c: &Value,
}

struct StartReg {
    r: Register_inner,
    v: &Value,
    c: &Value,
    pos: src::XPos,
}

// RegAllocState.free_reg frees up register r. Any current user of r is kicked out.
function (mutable s: &RegAllocState).free_reg(r: Register_inner) {
    if not s.allocatable.has_reg(r) and not s.is_g_reg(r) {
        return
    }
    let v = s.regs[r].v
    if v == nil {
        s.f.fatalf("tried to free an already free register %d\n", r)
    }
    if s.f.pass.debug > REG_DEBUG {
        fmt::printf("freeReg %s (dump %s/%s)\n", &s.registers[r], v, s.regs[r].c)
    }
    s.regs[r] = RegState {}
    s.values[v.id].regs = s.values[v.id].regs.remove_reg(r)
    s.used = s.used.remove_reg(r)
}

// RegAllocState.free_regs frees up all registers listed in m.
function (mutable s: &RegAllocState).free_regs(m: RegMask) {
    while not m.intersect(s.used).empty() {
        s.free_reg(s.pick_reg(m.intersect(s.used)))
    }
}

// RegAllocState.clobber_regs inserts instructions that clobber registers listed in m.
function (mutable s: &RegAllocState).clobber_regs(mutable m: RegMask) {
    m = m.intersect(s.allocatable.intersect(s.f.config.gp_reg_mask))
    while not m.empty() {
        let r = s.pick_reg(m)
        m = m.remove_reg(r)
        let x = s.cur_block.new_value0(src::no_x_pos, OP_CLOBBER_REG, types::type_void)
        s.f.set_home(x, &s.registers[r])
    }
}

// RegAllocState.set_orig records that c's original value is the same as
// v's original value.
function (mutable s: &RegAllocState).set_orig(c: &Value, v: &Value) {
    if c.id as integer >= s.orig.capacity() {
        let x = s.f.cache.alloc_value_slice((c.id as integer) + 1)
        x.copy_from(s.orig)
        s.f.cache.free_value_slice(s.orig)
        s.orig = x
    }
    while c.id as integer >= s.orig.length() {
        s.orig = s.orig.appending(nil)
    }
    if s.orig[c.id] != nil {
        s.f.fatalf("orig value set twice %s %s", c, v)
    }
    s.orig[c.id] = s.orig[v.id]
}

// RegAllocState.assign_reg assigns register r to hold c, a copy of v.
// r must be unused.
function (mutable s: &RegAllocState).assign_reg(r: Register_inner, v: &Value, c: &Value) {
    if s.f.pass.debug > REG_DEBUG {
        fmt::printf("assignReg %s %s/%s\n", &s.registers[r], v, c)
    }
    s.values[v.id].regs = s.values[v.id].regs.add_reg(r)
    s.f.set_home(c, &s.registers[r])
    if not s.allocatable.has_reg(r) and not s.is_g_reg(r) {
        return
    }
    if s.regs[r].v != nil {
        s.f.fatalf("tried to assign register %d to %s/%s but it is already used by %s", r, v, c, s.regs[r].v)
    }
    s.regs[r] = RegState { v: v, c: c }
    s.used = s.used.add_reg(r)
}

// RegAllocState.alloc_reg chooses a register from the set of registers in mask.
// If there is no unused register, a Value will be kicked out of
// a register to make room.
function (mutable s: &RegAllocState).alloc_reg(mutable mask: RegMask, mutable v: &Value) -> Register_inner {
    if v.on_wasm_stack {
        return NO_REGISTER
    }
    mask = mask.intersect(s.allocatable)
    mask = mask.minus(s.nospill)
    if mask.empty() {
        s.f.fatalf("no register available for %s", v.long_string())
    }
    if not mask.minus(s.used).empty() {
        let r = s.pick_reg(mask.minus(s.used))
        s.used_since_block_start = s.used_since_block_start.add_reg(r)
        return r
    }
    let mutable r: Register_inner = 0
    let mutable maxuse = (-1) as int32
    {
        let mutable t = 0 as Register_inner
        while t < s.num_regs {
            if not mask.has_reg(t) {
                t += 1
                continue
            }
            let v = s.regs[t].v
            {
                let n = s.values[v.id].uses.dist
                if n > maxuse {
                    r = t
                    maxuse = n
                }
            }
            t += 1
        }
    }
    if maxuse == -1 {
        s.f.fatalf("couldn't find register to spill")
    }
    if s.f.config.ctxt_field.arch.arch == sys::arch_wasm {
        s.free_reg(r)
        return r
    }
    let v2 = s.regs[r].v
    let m = s.compat_regs(v2.type).minus(s.used).minus(s.tmpused).remove_reg(r)
    if not m.empty() and not s.values[v2.id].rematerializeable and count_regs(s.values[v2.id].regs) == 1 {
        s.used_since_block_start = s.used_since_block_start.add_reg(r)
        let r2 = s.pick_reg(m)
        let c = s.cur_block.new_value1(v2.pos, OP_COPY, v2.type, s.regs[r].c)
        s.copies[c] = false
        if s.f.pass.debug > REG_DEBUG {
            fmt::printf("copy %s to %s : %s\n", v2, c, &s.registers[r2])
        }
        s.set_orig(c, v2)
        s.assign_reg(r2, v2, c)
    }
    if not s.used_since_block_start.has_reg(r) {
        if s.start_regs_mask.has_reg(r) {
            if s.f.pass.debug > REG_DEBUG {
                fmt::printf("dropped from startRegs: %s\n", &s.registers[r])
            }
            s.start_regs_mask = s.start_regs_mask.remove_reg(r)
        }
    }
    s.free_reg(r)
    s.used_since_block_start = s.used_since_block_start.add_reg(r)
    return r
}

// RegAllocState.make_spill returns a Value which represents the spilled value of v.
// b is the block in which the spill is used.
function (mutable s: &RegAllocState).make_spill(v: &Value, b: &Block) -> &Value {
    let mutable vi = &s.values[v.id]
    if vi.spill != nil {
        vi.restore_min = min(vi.restore_min, s.sdom[b.id].entry_field)
        vi.restore_max = max(vi.restore_max, s.sdom[b.id].exit_field)
        return vi.spill
    }
    let spill = s.f.new_value_no_block(OP_STORE_REG, v.type, v.pos)
    s.set_orig(spill, v)
    vi.spill = spill
    vi.restore_min = s.sdom[b.id].entry_field
    vi.restore_max = s.sdom[b.id].exit_field
    return spill
}

// RegAllocState.alloc_val_to_reg allocates v to a register selected from regMask and
// returns the register copy of v. Any previous user is kicked out and spilled
// (if necessary). Load code is added at the current pc. If nospill is set the
// allocated register is marked nospill so the assignment cannot be
// undone until the caller allows it by clearing nospill. Returns a
// *Value which is either v or a copy of v allocated to the chosen register.
function (mutable s: &RegAllocState).alloc_val_to_reg(mutable v: &Value, mutable mask: RegMask, nospill: boolean, mutable pos: src::XPos) -> &Value {
    if s.f.config.ctxt_field.arch.arch == sys::arch_wasm and v.rematerializeable() {
        let mutable c = v.copy_into_with_x_pos(s.cur_block, pos)
        c.on_wasm_stack = true
        s.set_orig(c, v)
        return c
    }
    if v.on_wasm_stack {
        return v
    }
    let vi = &s.values[v.id]
    pos = pos.with_not_stmt()
    if not mask.intersect(vi.regs).empty() {
        mask = mask.intersect(vi.regs)
        let mutable r = s.pick_reg(mask)
        if mask.has_reg(s.sp_reg) {
            r = s.sp_reg
        }
        if not s.allocatable.has_reg(r) {
            return v
        }
        if s.regs[r].v != v or s.regs[r].c == nil {
            panic("bad register state")
        }
        if nospill {
            s.nospill = s.nospill.add_reg(r)
        }
        s.used_since_block_start = s.used_since_block_start.add_reg(r)
        return s.regs[r].c
    }
    let mutable r: Register_inner = 0
    let on_wasm_stack = nospill and s.f.config.ctxt_field.arch.arch == sys::arch_wasm
    if not on_wasm_stack {
        r = s.alloc_reg(mask, v)
    }
    let mutable c: &Value = nil
    if not vi.regs.empty() {
        let mutable current: &Value = nil
        if not vi.regs.minus(s.allocatable).empty() {
            current = v
        } else {
            let r2 = s.pick_reg(vi.regs)
            if s.regs[r2].v != v {
                panic("bad register state")
            }
            current = s.regs[r2].c
            s.used_since_block_start = s.used_since_block_start.add_reg(r2)
        }
        c = s.cur_block.new_value1(pos, OP_COPY, v.type, current)
    } else if v.rematerializeable() {
        c = v.copy_into_with_x_pos(s.cur_block, pos)
        let source_mask = s.regspec(c).outputs[0].regs
        if mask.intersect(source_mask).empty() and not on_wasm_stack {
            s.set_orig(c, v)
            s.assign_reg(s.alloc_reg(source_mask, v), v, c)
            c = s.cur_block.new_value1(pos, OP_COPY, v.type, c)
        }
    } else {
        let spill = s.make_spill(v, s.cur_block)
        if s.f.pass.debug > LOG_SPILLS {
            s.f.warnl(vi.spill.pos, "load spill for %v from %v", v, spill)
        }
        c = s.cur_block.new_value1(pos, OP_LOAD_REG, v.type, spill)
        let source_mask = s.compat_regs(v.type)
        if not source_mask.has_reg(r) and not on_wasm_stack {
            s.set_orig(c, v)
            s.assign_reg(s.alloc_reg(source_mask, v), v, c)
            c = s.cur_block.new_value1(pos, OP_COPY, v.type, c)
        }
    }
    s.set_orig(c, v)
    if on_wasm_stack {
        c.on_wasm_stack = true
        return c
    }
    s.assign_reg(r, v, c)
    if c.op == OP_LOAD_REG and s.is_g_reg(r) {
        s.f.fatalf("allocValToReg.OpLoadReg targeting g: " + c.long_string())
    }
    if nospill {
        s.nospill = s.nospill.add_reg(r)
    }
    return c
}

//go:linkname is_leaf cmd/compile/internal/ssa.isLeaf
// is_leaf reports whether f performs any calls.
function is_leaf(f: &Func) -> boolean {
    for b in f.blocks {
        for v in b.values {
            if v.op.is_call() and not v.op.is_tail_call() {
                return false
            }
        }
    }
    return true
}

// Value.need_register reports whether v needs a register.
function (mutable v: &Value).need_register() -> boolean {
    return not v.type.is_memory() and not v.type.is_void() and not v.type.is_flags() and not v.type.is_tuple()
}

function (mutable s: &RegAllocState).init(mutable f: &Func) {
    s.f = f
    s.f.reg_alloc = s.f.cache.locs[..<0]
    s.registers = f.config.registers
    {
        let nr = s.registers.length()
        if nr == 0 or nr > NO_REGISTER as integer or nr > (unsafe::sizeof(RegMask {}) * 8) as integer {
            s.f.fatalf("bad number of registers: %d", nr)
        } else {
            s.num_regs = nr as Register_inner
        }
    }
    s.sp_reg = NO_REGISTER
    s.sb_reg = NO_REGISTER
    s.g_reg = NO_REGISTER
    s.zero_int_reg = NO_REGISTER
    {
        let mutable r = 0 as Register_inner
        while r < s.num_regs {
            when s.registers[r].string() is {
                "SP" => {
                    s.sp_reg = r
                }
                "SB" => {
                    s.sb_reg = r
                }
                "g" => {
                    s.g_reg = r
                }
                "ZERO" => {
                    s.zero_int_reg = r
                }
            }
            r += 1
        }
    }
    when NO_REGISTER is {
        s.sp_reg => {
            s.f.fatalf("no SP register found")
        }
        s.sb_reg => {
            s.f.fatalf("no SB register found")
        }
        s.g_reg => {
            if f.config.has_g_reg {
                s.f.fatalf("no g register found")
            }
        }
    }
    s.allocatable = s.f.config.gp_reg_mask.union(s.f.config.fp_reg_mask).union(s.f.config.special_reg_mask).union(s.f.config.simd_reg_mask)
    s.allocatable = s.allocatable.remove_reg(s.sp_reg)
    s.allocatable = s.allocatable.remove_reg(s.sb_reg)
    if s.f.config.has_g_reg {
        s.allocatable = s.allocatable.remove_reg(s.g_reg)
    }
    if s.zero_int_reg != NO_REGISTER {
        s.allocatable = s.allocatable.remove_reg(s.zero_int_reg)
    }
    if buildcfg::frame_pointer_enabled and s.f.config.fp_reg >= 0 {
        s.allocatable = s.allocatable.remove_reg(s.f.config.fp_reg as Register_inner)
    }
    if s.f.config.link_reg != -1 {
        if is_leaf(f) {
            s.allocatable = s.allocatable.remove_reg(s.f.config.link_reg as Register_inner)
        }
    }
    if s.f.config.ctxt_field.flag_dynlink {
        when s.f.config.arch is {
            "386" => {
            }
            "amd64" => {
                s.allocatable = s.allocatable.remove_reg(15)
            }
            "arm" => {
                s.allocatable = s.allocatable.remove_reg(9)
            }
            "arm64" => {
            }
            "loong64" => {
            }
            "ppc64" | "ppc64le" => {
            }
            "riscv64" => {
            }
            "s390x" => {
                s.allocatable = s.allocatable.remove_reg(11)
            }
            _ => {
                s.f.fe.fatalf(src::no_x_pos, "arch %s not implemented", s.f.config.arch)
            }
        }
    }
    s.visit_order = layout_regalloc_order(f)
    s.block_order = ([int32])::with_length(f.num_blocks())
    for (i, b) in s.visit_order {
        s.block_order[b.id] = i as int32
    }
    s.regs = ([RegState])::with_length(s.num_regs)
    let nv = f.num_values()
    if s.f.cache.regalloc_values.capacity() >= nv {
        s.f.cache.regalloc_values = s.f.cache.regalloc_values[..<nv]
    } else {
        s.f.cache.regalloc_values = ([ValState])::with_length(nv)
    }
    s.values = s.f.cache.regalloc_values
    s.orig = s.f.cache.alloc_value_slice(nv)
    s.copies = ({&Value: boolean})::new()
    for b in s.visit_order {
        for v in b.values {
            if v.need_register() {
                s.values[v.id].need_reg = true
                s.values[v.id].rematerializeable = v.rematerializeable()
                s.orig[v.id] = v
            }
        }
    }
    s.compute_live()
    s.end_regs = ([[EndReg]])::with_length(f.num_blocks())
    s.start_regs = ([[StartReg]])::with_length(f.num_blocks())
    s.spill_live = ([[ID]])::with_length(f.num_blocks())
    s.sdom = f.sdom()
    if f.config.ctxt_field.arch.arch == sys::arch_wasm {
        let mutable can_live_on_stack = f.new_sparse_set(f.num_values())
        defer f.ret_sparse_set(can_live_on_stack)
        for b in f.blocks {
            can_live_on_stack.clear()
            for c in b.control_values() {
                if c.uses == 1 and not opcode_table[c.op].generic {
                    can_live_on_stack.add(c.id)
                }
            }
            {
                let mutable i = b.values.length() - 1
                while i >= 0 {
                    let mutable v = b.values[i]
                    if can_live_on_stack.contains(v.id) {
                        v.on_wasm_stack = true
                    } else {
                        can_live_on_stack.clear()
                    }
                    for arg in v.args {
                        if arg.uses == 1 and arg.block == v.block and not arg.type.is_memory() and not opcode_table[arg.op].generic {
                            can_live_on_stack.add(arg.id)
                        }
                    }
                    i -= 1
                }
            }
        }
    }
    if base::flag.clobber_dead_reg and s.f.blocks.length() <= 10000 {
        s.do_clobber = true
    }
}

function (mutable s: &RegAllocState).close() {
    s.f.cache.free_value_slice(s.orig)
}

// Adds a use record for id at distance dist from the start of the block.
// All calls to addUse must happen with nonincreasing dist.
function (mutable s: &RegAllocState).add_use(id: ID, dist: int32, pos: src::XPos) {
    let mutable r = s.free_use_records
    if r != nil {
        s.free_use_records = r.next
    } else {
        r = &Use {}
    }
    r.dist = dist
    r.pos = pos
    r.next = s.values[id].uses
    s.values[id].uses = r
    if r.next != nil and dist > r.next.dist {
        s.f.fatalf("uses added in wrong order")
    }
}

// RegAllocState.advance_uses advances the uses of v's args from the state before v to the state after v.
// Any values which have no more uses are deallocated from registers.
function (mutable s: &RegAllocState).advance_uses(v: &Value) {
    for a in v.args {
        if not s.values[a.id].need_reg {
            continue
        }
        let mutable ai = &s.values[a.id]
        let mutable r = ai.uses
        ai.uses = r.next
        if r.next == nil or (not opcode_table[a.op].fixed_reg and r.next.dist > s.next_call[s.cur_idx]) {
            s.free_regs(ai.regs)
        }
        r.next = s.free_use_records
        s.free_use_records = r
    }
    s.drop_if_unused(v)
}

// Drop v from registers if it isn't used again, or its only uses are after
// a call instruction.
function (mutable s: &RegAllocState).drop_if_unused(v: &Value) {
    if not s.values[v.id].need_reg {
        return
    }
    let vi = &s.values[v.id]
    let r = vi.uses
    let mutable next_call = s.next_call[s.cur_idx]
    if opcode_table[v.op].call {
        if s.cur_idx == s.next_call.length() - 1 {
            next_call = math::MAX_INT32
        } else {
            next_call = s.next_call[s.cur_idx + 1]
        }
    }
    if r == nil or (not opcode_table[v.op].fixed_reg and r.dist > next_call) {
        s.free_regs(vi.regs)
    }
}

// RegAllocState.live_after_current_instruction reports whether v is live after
// the current instruction is completed.  v must be used by the
// current instruction.
function (s: &RegAllocState).live_after_current_instruction(mutable v: &Value) -> boolean {
    let mutable u = s.values[v.id].uses
    if u == nil {
        panic(fmt::errorf("u is nil, v = %s, s.values[v.ID] = %v", v.long_string(), s.values[v.id]))
    }
    let d = u.dist
    while u != nil and u.dist == d {
        u = u.next
    }
    return u != nil and u.dist > d
}

// Sets the state of the registers to that encoded in regs.
function (mutable s: &RegAllocState).set_state(regs: [EndReg]) {
    s.free_regs(s.used)
    for x in regs {
        s.assign_reg(x.r, x.v, x.c)
    }
}

// RegAllocState.compat_regs returns the set of registers which can store a type t.
function (s: &RegAllocState).compat_regs(mutable t: &types::Type) -> RegMask {
    let mutable m = RegMask {}
    if t.is_tuple() or t.is_flags() {
        return RegMask {}
    }
    if t.is_simd() {
        if t.size() > 8 {
            return s.f.config.simd_reg_mask.intersect(s.allocatable)
        } else {
            return s.f.config.gp_reg_mask.intersect(s.allocatable)
        }
    }
    if t.is_float() or t == types::type_int128 {
        if t.kind() == types::TFLOAT32 and not s.f.config.fp32_reg_mask.empty() {
            m = s.f.config.fp32_reg_mask
        } else if t.kind() == types::TFLOAT64 and not s.f.config.fp64_reg_mask.empty() {
            m = s.f.config.fp64_reg_mask
        } else {
            m = s.f.config.fp_reg_mask
        }
    } else {
        m = s.f.config.gp_reg_mask
    }
    return m.intersect(s.allocatable)
}

// RegAllocState.regspec returns the regInfo for operation op.
function (mutable s: &RegAllocState).regspec(mutable v: &Value) -> RegInfo {
    let op = v.op
    if op == OP_CONVERT {
        let m = s.allocatable.intersect(s.f.config.gp_reg_mask)
        return RegInfo { inputs: [InputInfo { regs: m }], outputs: [OutputInfo { regs: m }] }
    }
    if op == OP_ARG_INT_REG {
        let reg = v.block.func.config.int_param_regs[v.aux_int8()]
        return RegInfo { outputs: [OutputInfo { regs: reg_mask_at(reg as Register_inner) }] }
    }
    if op == OP_ARG_FLOAT_REG {
        let reg = v.block.func.config.float_param_regs[v.aux_int8()]
        return RegInfo { outputs: [OutputInfo { regs: reg_mask_at(reg as Register_inner) }] }
    }
    if op.is_call() {
        {
            let (mutable ac, ok) = try_as<&AuxCall>(v.aux)
            if ok and ac.reg_field != nil {
                return *ac.reg(&opcode_table[op].reg, s.f.config)
            }
        }
    }
    if op == OP_MAKE_RESULT and s.f.own_aux.reg_field != nil {
        return *s.f.own_aux.result_reg(s.f.config)
    }
    return opcode_table[op].reg
}

function (s: &RegAllocState).is_g_reg(r: Register_inner) -> boolean {
    return s.f.config.has_g_reg and s.g_reg == r
}

//go:linkname tmp_val cmd/compile/internal/ssa.tmpVal
// Dummy value used to represent the value being held in a temporary register.
let mutable tmp_val: Value

function (mutable s: &RegAllocState).regalloc(mutable f: &Func) {
    let mutable reg_val_live_set = f.new_sparse_set(f.num_values())
    defer f.ret_sparse_set(reg_val_live_set)
    let mutable old_sched: [&Value] = nil
    let mutable phis: [&Value] = nil
    let mutable phi_regs: [Register_inner] = nil
    let mutable args: [&Value] = nil
    let mutable desired = DesiredState {}
    let mutable desired_second_reg = ({ID: [Register_inner; 4]})::new()
    // Desired registers for inputs & outputs for each instruction in the block.
    struct Dentry {
        out: [Register_inner; 4],
        in: [[Register_inner; 4]; 3],
    }
    let mutable dinfo: [Dentry] = nil
    if f.entry != f.blocks[0] {
        f.fatalf("entry block must be first")
    }
    for b in s.visit_order {
        if s.f.pass.debug > REG_DEBUG {
            fmt::printf("Begin processing block %v\n", b)
        }
        s.cur_block = b
        s.start_regs_mask = RegMask {}
        s.used_since_block_start = RegMask {}
        desired_second_reg.clear()
        reg_val_live_set.clear()
        if s.live != nil {
            for e in s.live[b.id] {
                s.add_use(e.id, (b.values.length() as int32) + e.dist, e.pos)
                reg_val_live_set.add(e.id)
            }
        }
        for v in b.control_values() {
            if s.values[v.id].need_reg {
                s.add_use(v.id, b.values.length() as int32, b.pos)
                reg_val_live_set.add(v.id)
            }
        }
        if s.next_call.capacity() < b.values.length() {
            let c = s.next_call.capacity()
            s.next_call = s.next_call[..<c].extend(([int32])::with_length(b.values.length() - c))
        } else {
            s.next_call = s.next_call[..<b.values.length()]
        }
        let mutable next_call: int32 = math::MAX_INT32
        {
            let mutable i = b.values.length() - 1
            while i >= 0 {
                let v = b.values[i]
                reg_val_live_set.remove(v.id)
                if v.op == OP_PHI {
                    s.next_call[i] = next_call
                    i -= 1
                    continue
                }
                if opcode_table[v.op].call {
                    reg_val_live_set.clear()
                    if s.sp != 0 and s.values[s.sp].uses != nil {
                        reg_val_live_set.add(s.sp)
                    }
                    if s.sb != 0 and s.values[s.sb].uses != nil {
                        reg_val_live_set.add(s.sb)
                    }
                    next_call = i as int32
                }
                for a in v.args {
                    if not s.values[a.id].need_reg {
                        continue
                    }
                    s.add_use(a.id, i as int32, v.pos)
                    reg_val_live_set.add(a.id)
                }
                s.next_call[i] = next_call
                i -= 1
            }
        }
        if s.f.pass.debug > REG_DEBUG {
            fmt::printf("use distances for %s\n", b)
            for i in 0..<s.values.length() {
                let vi = &s.values[i]
                let mutable u = vi.uses
                if u == nil {
                    continue
                }
                fmt::printf("  v%d:", i)
                while u != nil {
                    fmt::printf(" %d", u.dist)
                    u = u.next
                }
                fmt::println()
            }
        }
        let mutable nphi = 0
        for v in b.values {
            if v.op != OP_PHI {
                break
            }
            nphi += 1
        }
        phis = phis[..<0].extend(b.values[..<nphi])
        old_sched = old_sched[..<0].extend(b.values[nphi..])
        b.values = b.values[..<0]
        if b == f.entry {
            if nphi > 0 {
                f.fatalf("phis in entry block")
            }
        } else if b.preds.length() == 1 {
            s.set_state(s.end_regs[b.preds[0].b.id])
            if nphi > 0 {
                f.fatalf("phis in single-predecessor block")
            }
            {
                let mutable r = 0 as Register_inner
                while r < s.num_regs {
                    let v = s.regs[r].v
                    if v != nil and not reg_val_live_set.contains(v.id) {
                        s.free_reg(r)
                    }
                    r += 1
                }
            }
        } else {
            let mutable idx = -1
            for (i, p) in b.preds {
                let mutable pb = p.b
                if s.block_order[pb.id] >= s.block_order[b.id] {
                    continue
                }
                if idx == -1 {
                    idx = i
                    continue
                }
                let mutable p_sel = b.preds[idx].b
                if s.spill_live[pb.id].length() < s.spill_live[p_sel.id].length() {
                    idx = i
                } else if s.spill_live[pb.id].length() == s.spill_live[p_sel.id].length() {
                    if (pb.likely_branch() and not p_sel.likely_branch()) or s.block_order[pb.id] < s.block_order[p_sel.id] {
                        idx = i
                    }
                }
            }
            if idx < 0 {
                f.fatalf("bad visitOrder, no predecessor of %s has been visited before it", b)
            }
            let mutable p = b.preds[idx].b
            s.set_state(s.end_regs[p.id])
            if s.f.pass.debug > REG_DEBUG {
                fmt::printf("starting merge block %s with end state of %s:\n", b, p)
                for x in s.end_regs[p.id] {
                    fmt::printf("  %s: orig:%s cache:%s\n", &s.registers[x.r], x.v, x.c)
                }
            }
            phi_regs = phi_regs[..<0]
            let mutable phi_used = RegMask {}
            for v in phis {
                if not s.values[v.id].need_reg {
                    phi_regs = phi_regs.appending(NO_REGISTER)
                    continue
                }
                let a = v.args[idx]
                let m = s.values[a.id].regs.minus(phi_used).intersect(s.allocatable)
                if not m.empty() {
                    let r = s.pick_reg(m)
                    phi_used = phi_used.add_reg(r)
                    phi_regs = phi_regs.appending(r)
                } else {
                    phi_regs = phi_regs.appending(NO_REGISTER)
                }
            }
            for (i, v) in phis {
                if not s.values[v.id].need_reg {
                    continue
                }
                let a = v.args[idx]
                let r = phi_regs[i]
                if r == NO_REGISTER {
                    continue
                }
                if reg_val_live_set.contains(a.id) {
                    let m = s.compat_regs(a.type).minus(s.used).minus(phi_used)
                    if not m.empty() and not s.values[a.id].rematerializeable and count_regs(s.values[a.id].regs) == 1 {
                        let r2 = s.pick_reg(m)
                        let c = p.new_value1(a.pos, OP_COPY, a.type, s.regs[r].c)
                        s.copies[c] = false
                        if s.f.pass.debug > REG_DEBUG {
                            fmt::printf("copy %s to %s : %s\n", a, c, &s.registers[r2])
                        }
                        s.set_orig(c, a)
                        s.assign_reg(r2, a, c)
                        s.end_regs[p.id] = s.end_regs[p.id].appending(EndReg { r: r2, v: a, c: c })
                    }
                }
                s.free_reg(r)
            }
            b.values = b.values.extend(phis)
            for (i, v) in phis {
                if not s.values[v.id].need_reg {
                    continue
                }
                if phi_regs[i] != NO_REGISTER {
                    continue
                }
                let mutable m = s.compat_regs(v.type).minus(phi_used).minus(s.used)
                for (i, pe) in b.preds {
                    if i == idx {
                        continue
                    }
                    let mutable ri = NO_REGISTER
                    for er in s.end_regs[pe.b.id] {
                        if er.v == s.orig[v.args[i].id] {
                            ri = er.r
                            break
                        }
                    }
                    if ri != NO_REGISTER and m.has_reg(ri) {
                        m = reg_mask_at(ri)
                        break
                    }
                }
                if not m.empty() {
                    let r = s.pick_reg(m)
                    phi_regs[i] = r
                    phi_used = phi_used.add_reg(r)
                }
            }
            for (i, v) in phis {
                if not s.values[v.id].need_reg {
                    continue
                }
                let r = phi_regs[i]
                if r == NO_REGISTER {
                    s.values[v.id].spill = v
                    continue
                }
                s.assign_reg(r, v, v)
            }
            {
                let mutable r = 0 as Register_inner
                while r < s.num_regs {
                    if phi_used.has_reg(r) {
                        r += 1
                        continue
                    }
                    let v = s.regs[r].v
                    if v != nil and not reg_val_live_set.contains(v.id) {
                        s.free_reg(r)
                    }
                    r += 1
                }
            }
            let mutable reg_list = ([StartReg])::with_capacity(32)
            {
                let mutable r = 0 as Register_inner
                while r < s.num_regs {
                    let v = s.regs[r].v
                    if v == nil {
                        r += 1
                        continue
                    }
                    if phi_used.has_reg(r) {
                        r += 1
                        continue
                    }
                    reg_list = reg_list.appending(StartReg { r: r, v: v, c: s.regs[r].c, pos: s.values[v.id].uses.pos })
                    s.start_regs_mask = s.start_regs_mask.add_reg(r)
                    r += 1
                }
            }
            s.start_regs[b.id] = ([StartReg])::with_length(reg_list.length())
            s.start_regs[b.id].copy_from(reg_list)
            if s.f.pass.debug > REG_DEBUG {
                fmt::printf("after phis\n")
                for x in s.start_regs[b.id] {
                    fmt::printf("  %s: v%d\n", &s.registers[x.r], x.v.id)
                }
            }
        }
        for (i, v) in phis {
            s.cur_idx = i
            s.drop_if_unused(v)
        }
        {
            let l = old_sched.length()
            if dinfo.capacity() < l {
                dinfo = ([Dentry])::with_length(l)
            } else {
                dinfo = dinfo[..<l]
                dinfo.clear()
            }
        }
        if s.desired != nil {
            desired.copy(&s.desired[b.id])
        }
        for e in b.succs {
            let succ = e.b
            for x in s.start_regs[succ.id] {
                desired.add(x.v.id, x.r)
            }
            let pidx = e.i
            for v in succ.values {
                if v.op != OP_PHI {
                    break
                }
                if not s.values[v.id].need_reg {
                    continue
                }
                let (mutable rp, mutable ok) = try_as<&Register>(s.f.get_home(v.id))
                if not ok {
                    for a in v.args {
                        (rp, ok) = try_as<&Register>(s.f.get_home(a.id))
                        if ok {
                            break
                        }
                    }
                    if not ok {
                        continue
                    }
                }
                desired.add(v.args[pidx].id, rp.num as Register_inner)
            }
        }
        {
            let mutable i = old_sched.length() - 1
            while i >= 0 {
                let v = old_sched[i]
                let prefs = desired.remove(v.id)
                let regspec = s.regspec(v)
                desired.clobber(regspec.clobbers)
                for j in regspec.inputs {
                    if count_regs(j.regs) != 1 {
                        continue
                    }
                    desired.clobber(j.regs)
                    desired.add(v.args[j.idx].id, s.pick_reg(j.regs))
                }
                if opcode_table[v.op].result_in_arg0 or v.op == OP_AMD64_ADD_QCONST or v.op == OP_AMD64_ADD_LCONST or v.op == OP_SELECT0 {
                    if opcode_table[v.op].commutative {
                        desired.add_list(v.args[1].id, prefs)
                    }
                    desired.add_list(v.args[0].id, prefs)
                }
                dinfo[i].out = prefs
                for (j, a) in v.args {
                    if j >= dinfo[i].in.length() {
                        break
                    }
                    dinfo[i].in[j] = desired.get(a.id)
                }
                if v.op == OP_SELECT1 and prefs[0] != NO_REGISTER {
                    desired_second_reg[v.args[0].id] = prefs
                }
                i -= 1
            }
        }
        for (idx, v) in old_sched {
            s.cur_idx = nphi + idx
            let mutable tmp_reg = NO_REGISTER
            if s.f.pass.debug > REG_DEBUG {
                fmt::printf("  processing %s\n", v.long_string())
            }
            let regspec = s.regspec(v)
            if v.op == OP_PHI {
                f.fatalf("phi %s not at start of block", v)
            }
            if opcode_table[v.op].fixed_reg {
                when v.op is {
                    OP_SP => {
                        s.assign_reg(s.sp_reg, v, v)
                        s.sp = v.id
                    }
                    OP_SB => {
                        s.assign_reg(s.sb_reg, v, v)
                        s.sb = v.id
                    }
                    OP_ARM64_ZERO | OP_LOONG64_ZERO | OP_MIPS64_ZERO => {
                        s.assign_reg(s.zero_int_reg, v, v)
                    }
                    OP_AMD64_ZERO128 | OP_AMD64_ZERO256 | OP_AMD64_ZERO512 => {
                        let regspec = s.regspec(v)
                        let m = regspec.outputs[0].regs
                        if count_regs(m) != 1 {
                            f.fatalf("bad fixed-register op %s", v)
                        }
                        s.assign_reg(s.pick_reg(m), v, v)
                    }
                    _ => {
                        f.fatalf("unknown fixed-register op %s", v)
                    }
                }
                b.values = b.values.appending(v)
                s.advance_uses(v)
                continue
            }
            if v.op == OP_SELECT0 or v.op == OP_SELECT1 or v.op == OP_SELECT_N {
                if s.values[v.id].need_reg {
                    if v.op == OP_SELECT_N {
                        s.assign_reg((assert_as<&Register>(assert_as<LocResults>(s.f.get_home(v.args[0].id))[v.aux_int as integer])).num as Register_inner, v, v)
                    } else {
                        let mutable i = 0
                        if v.op == OP_SELECT1 {
                            i = 1
                        }
                        s.assign_reg((assert_as<&Register>(assert_as<LocPair>(s.f.get_home(v.args[0].id))[i])).num as Register_inner, v, v)
                    }
                }
                b.values = b.values.appending(v)
                s.advance_uses(v)
                continue
            }
            if v.op == OP_GET_G and s.f.config.has_g_reg {
                if s.regs[s.g_reg].v != nil {
                    s.free_reg(s.g_reg)
                }
                s.assign_reg(s.g_reg, v, v)
                b.values = b.values.appending(v)
                s.advance_uses(v)
                continue
            }
            if v.op == OP_ARG {
                s.values[v.id].spill = v
                b.values = b.values.appending(v)
                s.advance_uses(v)
                continue
            }
            if v.op == OP_KEEP_ALIVE {
                s.advance_uses(v)
                let a = v.args[0]
                let vi = &s.values[a.id]
                if vi.regs.empty() and not vi.rematerializeable {
                    v.set_arg(0, s.make_spill(a, b))
                } else {
                    {
                        let (_, ok) = try_as<&ir::Name>(a.aux)
                        if ok and vi.rematerializeable {
                            v.op = OP_VAR_LIVE
                            v.set_args1(v.args[1])
                            v.aux = a.aux
                        } else {
                            v.op = OP_COPY
                            v.set_args1(v.args[1])
                        }
                    }
                }
                b.values = b.values.appending(v)
                continue
            }
            if regspec.inputs.length() == 0 and regspec.outputs.length() == 0 {
                if s.do_clobber and v.op.is_call() {
                    s.clobber_regs(regspec.clobbers)
                }
                s.free_regs(regspec.clobbers)
                b.values = b.values.appending(v)
                s.advance_uses(v)
                continue
            }
            if s.values[v.id].rematerializeable {
                for a in v.args {
                    a.uses -= 1
                }
                s.advance_uses(v)
                continue
            }
            if s.f.pass.debug > REG_DEBUG {
                fmt::printf("value %s\n", v.long_string())
                fmt::printf("  out:")
                for r in dinfo[idx].out {
                    if r != NO_REGISTER {
                        fmt::printf(" %s", &s.registers[r])
                    }
                }
                fmt::println()
                {
                    let mutable i = 0
                    while i < v.args.length() and i < 3 {
                        fmt::printf("  in%d:", i)
                        for r in dinfo[idx].in[i] {
                            if r != NO_REGISTER {
                                fmt::printf(" %s", &s.registers[r])
                            }
                        }
                        fmt::println()
                        i += 1
                    }
                }
            }
            args = args[..<0].extend(([&Value])::with_length(v.args.length()))
            for (i, a) in v.args {
                if not s.values[a.id].need_reg {
                    args[i] = a
                }
            }
            for i in regspec.inputs {
                let mask = i.regs
                if count_regs(mask) == 1 and not mask.intersect(s.values[v.args[i.idx].id].regs).empty() {
                    args[i.idx] = s.alloc_val_to_reg(v.args[i.idx], mask, true, v.pos)
                }
            }
            loop {
                let mutable freed = false
                for i in regspec.inputs {
                    if args[i.idx] != nil {
                        continue
                    }
                    let mask = i.regs
                    if count_regs(mask) == 1 and not mask.minus(s.used).empty() {
                        args[i.idx] = s.alloc_val_to_reg(v.args[i.idx], mask, true, v.pos)
                        let oldregs = s.values[v.args[i.idx].id].regs
                        if oldregs.minus(regspec.clobbers).empty() or not s.live_after_current_instruction(v.args[i.idx]) {
                            s.free_regs(oldregs.minus(mask).minus(s.nospill))
                            freed = true
                        }
                    }
                }
                if not freed {
                    break
                }
            }
            for i in regspec.inputs {
                if args[i.idx] != nil {
                    continue
                }
                let mutable mask = i.regs
                if mask.intersect(s.values[v.args[i.idx].id].regs).empty() {
                    mask = mask.intersect(s.allocatable)
                    mask = mask.minus(s.nospill)
                    if i.idx < 3 {
                        for r in dinfo[idx].in[i.idx] {
                            if r != NO_REGISTER and mask.minus(s.used).has_reg(r) {
                                mask = reg_mask_at(r)
                                break
                            }
                        }
                    }
                    if not mask.minus(desired.avoid).empty() {
                        mask = mask.minus(desired.avoid)
                    }
                }
                if mask.intersect(s.values[v.args[i.idx].id].regs).has_reg(s.sp_reg) {
                    mask = reg_mask_at(s.sp_reg)
                }
                args[i.idx] = s.alloc_val_to_reg(v.args[i.idx], mask, true, v.pos)
            }
            if opcode_table[v.op].result_in_arg0 {
                let mutable m = RegMask {}
                if not s.live_after_current_instruction(v.args[0]) {
                    jump 'ok
                }
                if opcode_table[v.op].commutative and not s.live_after_current_instruction(v.args[1]) {
                    (args[0], args[1]) = (args[1], args[0])
                    jump 'ok
                }
                if s.values[v.args[0].id].rematerializeable {
                    jump 'ok
                }
                if opcode_table[v.op].commutative and s.values[v.args[1].id].rematerializeable {
                    (args[0], args[1]) = (args[1], args[0])
                    jump 'ok
                }
                if count_regs(s.values[v.args[0].id].regs) >= 2 {
                    jump 'ok
                }
                if opcode_table[v.op].commutative and count_regs(s.values[v.args[1].id].regs) >= 2 {
                    (args[0], args[1]) = (args[1], args[0])
                    jump 'ok
                }
                m = s.compat_regs(v.args[0].type).minus(s.used)
                if m.empty() {
                    jump 'ok
                }
                for r in dinfo[idx].out {
                    if r != NO_REGISTER and m.intersect(regspec.outputs[0].regs).has_reg(r) {
                        m = reg_mask_at(r)
                        args[0] = s.alloc_val_to_reg(v.args[0], m, true, v.pos)
                        jump 'ok
                    }
                }
                for r in dinfo[idx].in[0] {
                    if r != NO_REGISTER and m.has_reg(r) {
                        m = reg_mask_at(r)
                        let c = s.alloc_val_to_reg(v.args[0], m, true, v.pos)
                        s.copies[c] = false
                        jump 'ok
                    }
                }
                if opcode_table[v.op].commutative {
                    for r in dinfo[idx].in[1] {
                        if r != NO_REGISTER and m.has_reg(r) {
                            m = reg_mask_at(r)
                            let c = s.alloc_val_to_reg(v.args[1], m, true, v.pos)
                            s.copies[c] = false
                            (args[0], args[1]) = (args[1], args[0])
                            jump 'ok
                        }
                    }
                }
                if not m.minus(desired.avoid).empty() {
                    m = m.minus(desired.avoid)
                }
                let c = s.alloc_val_to_reg(v.args[0], m, true, v.pos)
                s.copies[c] = false
                if regspec.outputs[0].regs.has_reg((assert_as<&Register>(s.f.get_home(c.id))).num as Register_inner) {
                    {
                        let (rp, ok) = try_as<&Register>(s.f.get_home(args[0].id))
                        if ok {
                            let r = rp.num as Register_inner
                            for r2 in dinfo[idx].in[0] {
                                if r == r2 {
                                    args[0] = c
                                    break
                                }
                            }
                        }
                    }
                }
            }
            label 'ok:
            let mutable i = 0
            while i < 2 {
                if not ((i == 0 and regspec.clobbers_arg0) or (i == 1 and regspec.clobbers_arg1)) {
                    i += 1
                    continue
                }
                if not s.live_after_current_instruction(v.args[i]) {
                    i += 1
                    continue
                }
                if s.values[v.args[i].id].rematerializeable {
                    i += 1
                    continue
                }
                if count_regs(s.values[v.args[i].id].regs) >= 2 {
                    i += 1
                    continue
                }
                let m = s.compat_regs(v.args[i].type).minus(s.used)
                if m.empty() {
                    i += 1
                    continue
                }
                let c = s.alloc_val_to_reg(v.args[i], m, true, v.pos)
                s.copies[c] = false
                i += 1
            }
            if opcode_table[v.op].need_int_temp {
                let mutable m = s.allocatable.intersect(s.f.config.gp_reg_mask)
                for out in regspec.outputs {
                    if count_regs(out.regs) == 1 {
                        m = m.minus(out.regs)
                    }
                }
                if not m.minus(desired.avoid).minus(s.nospill).empty() {
                    m = m.minus(desired.avoid)
                }
                tmp_reg = s.alloc_reg(m, &tmp_val)
                s.nospill = s.nospill.add_reg(tmp_reg)
                s.tmpused = s.tmpused.add_reg(tmp_reg)
            }
            if regspec.clobbers_arg0 {
                s.free_reg((assert_as<&Register>(s.f.get_home(args[0].id))).num as Register_inner)
            }
            if regspec.clobbers_arg1 and not (regspec.clobbers_arg0 and s.f.get_home(args[0].id) == s.f.get_home(args[1].id)) {
                s.free_reg((assert_as<&Register>(s.f.get_home(args[1].id))).num as Register_inner)
            }
            if not opcode_table[v.op].result_not_in_args {
                s.tmpused = s.nospill
                s.nospill = RegMask {}
                s.advance_uses(v)
            }
            if s.do_clobber and v.op.is_call() {
                s.clobber_regs(regspec.clobbers.minus(s.tmpused).minus(s.nospill))
            }
            s.free_regs(regspec.clobbers)
            s.tmpused = s.tmpused.union(regspec.clobbers)
            {
                let mutable out_regs = no_registers
                let mutable max_out_idx = -1
                let mutable used = RegMask {}
                if tmp_reg != NO_REGISTER {
                    used = used.add_reg(tmp_reg)
                }
                for out in regspec.outputs {
                    if out.regs.empty() {
                        continue
                    }
                    let mutable mask = out.regs.intersect(s.allocatable).minus(used)
                    if mask.empty() {
                        s.f.fatalf("can't find any output register %s", v.long_string())
                    }
                    if opcode_table[v.op].result_in_arg0 and out.idx == 0 {
                        if not opcode_table[v.op].commutative {
                            let r = (assert_as<&Register>(s.f.get_home(args[0].id))).num as Register_inner
                            if not mask.has_reg(r) {
                                s.f.fatalf("resultInArg0 value's input %v cannot be an output of %s", assert_as<&Register>(s.f.get_home(args[0].id)), v.long_string())
                            }
                            mask = reg_mask_at(r)
                        } else {
                            let r0 = (assert_as<&Register>(s.f.get_home(args[0].id))).num as Register_inner
                            let r1 = (assert_as<&Register>(s.f.get_home(args[1].id))).num as Register_inner
                            let mutable found = false
                            for r in dinfo[idx].out {
                                if (r == r0 or r == r1) and mask.minus(s.used).has_reg(r) {
                                    mask = reg_mask_at(r)
                                    found = true
                                    if r == r1 {
                                        (args[0], args[1]) = (args[1], args[0])
                                    }
                                    break
                                }
                            }
                            if not found {
                                mask = reg_mask_at(r0)
                            }
                        }
                    }
                    if out.idx == 0 {
                        for r in dinfo[idx].out {
                            if r != NO_REGISTER and mask.minus(s.used).has_reg(r) {
                                mask = reg_mask_at(r)
                                break
                            }
                        }
                    }
                    if out.idx == 1 {
                        {
                            let (prefs, ok) = desired_second_reg[v.id]
                            if ok {
                                for r in prefs {
                                    if r != NO_REGISTER and mask.minus(s.used).has_reg(r) {
                                        mask = reg_mask_at(r)
                                        break
                                    }
                                }
                            }
                        }
                    }
                    if not mask.minus(desired.avoid).minus(s.nospill).minus(s.used).empty() {
                        mask = mask.minus(desired.avoid)
                    }
                    let r = s.alloc_reg(mask, v)
                    if out.idx > max_out_idx {
                        max_out_idx = out.idx
                    }
                    out_regs[out.idx] = r
                    used = used.add_reg(r)
                    s.tmpused = s.tmpused.add_reg(r)
                }
                if v.type.is_tuple() {
                    let mutable out_locs: LocPair = LocPair::zero()
                    {
                        let r = out_regs[0]
                        if r != NO_REGISTER {
                            out_locs[0] = &s.registers[r]
                        }
                    }
                    {
                        let r = out_regs[1]
                        if r != NO_REGISTER {
                            out_locs[1] = &s.registers[r]
                        }
                    }
                    s.f.set_home(v, out_locs)
                } else if v.type.is_results() {
                    let mutable out_locs = LocResults::with_length_and_capacity(max_out_idx + 1, max_out_idx + 1)
                    {
                        let mutable i = 0
                        while i <= max_out_idx {
                            {
                                let r = out_regs[i]
                                if r != NO_REGISTER {
                                    out_locs[i] = &s.registers[r]
                                }
                            }
                            i += 1
                        }
                    }
                    s.f.set_home(v, out_locs)
                } else {
                    {
                        let r = out_regs[0]
                        if r != NO_REGISTER {
                            s.assign_reg(r, v, v)
                        }
                    }
                }
                if tmp_reg != NO_REGISTER {
                    if s.f.temp_regs == nil {
                        s.f.temp_regs = ({ID: &Register})::new()
                    }
                    s.f.temp_regs[v.id] = &s.registers[tmp_reg]
                }
            }
            if opcode_table[v.op].result_not_in_args {
                s.nospill = RegMask {}
                s.advance_uses(v)
            }
            s.tmpused = RegMask {}
            for (i, a) in args {
                v.set_arg(i, a)
            }
            b.values = b.values.appending(v)
            s.drop_if_unused(v)
        }
        let controls = ([&Value])::with_capacity(2).extend(b.control_values())
        for (i, v) in b.control_values() {
            if not s.values[v.id].need_reg {
                continue
            }
            if s.f.pass.debug > REG_DEBUG {
                fmt::printf("  processing control %s\n", v.long_string())
            }
            b.replace_control(i, s.alloc_val_to_reg(v, s.compat_regs(v.type), false, b.pos))
        }
        for v in controls {
            let mutable vi = &s.values[v.id]
            if not vi.need_reg {
                continue
            }
            let mutable u = vi.uses
            vi.uses = u.next
            if u.next == nil {
                s.free_regs(vi.regs)
            }
            u.next = s.free_use_records
            s.free_use_records = u
        }
        if b.succs.length() == 1 {
            if s.f.config.has_g_reg and s.regs[s.g_reg].v != nil {
                s.free_reg(s.g_reg)
            }
            if s.block_order[b.id] > s.block_order[b.succs[0].b.id] {
                jump 'badloop
            }
            let top = b.succs[0].b
            let loop_count = s.loopnest.b2l[top.id]
            if loop_count == nil or loop_count.header != top or loop_count.contains_unavoidable_call {
                jump 'badloop
            }
            let mutable phi_args = reg_val_live_set
            phi_args.clear()
            for v in b.succs[0].b.values {
                if v.op == OP_PHI {
                    phi_args.add(v.args[b.succs[0].i].id)
                }
            }
            let mutable likely_used_regs = RegMask {}
            for live in s.live[b.id] {
                if live.dist < UNLIKELY_DISTANCE {
                    likely_used_regs = likely_used_regs.union(s.values[live.id].regs)
                }
            }
            for live in s.live[b.id] {
                if live.dist >= UNLIKELY_DISTANCE {
                    continue
                }
                let vid = live.id
                let vi = &s.values[vid]
                let v = s.orig[vid]
                if phi_args.contains(vid) {
                    if not vi.regs.intersect(s.compat_regs(v.type)).empty() {
                        continue
                    }
                } else {
                    if not vi.regs.empty() {
                        continue
                    }
                    if vi.rematerializeable {
                        continue
                    }
                }
                if vi.rematerializeable and s.f.config.ctxt_field.arch.arch == sys::arch_wasm {
                    continue
                }
                let mutable m = s.compat_regs(v.type).minus(likely_used_regs)
                if m.empty() {
                    continue
                }
                label 'outerloop:
                for e in desired.entries {
                    if e.id != v.id {
                        continue
                    }
                    for r in e.regs {
                        if r != NO_REGISTER and m.has_reg(r) {
                            m = reg_mask_at(r)
                            break 'outerloop
                        }
                    }
                }
                if not m.minus(desired.avoid).empty() {
                    m = m.minus(desired.avoid)
                }
                s.alloc_val_to_reg(v, m, false, b.pos)
                likely_used_regs = likely_used_regs.union(s.values[v.id].regs)
            }
        }
        label 'badloop:
        let mutable k = 0
        {
            let mutable r = 0 as Register_inner
            while r < s.num_regs {
                let v = s.regs[r].v
                if v == nil {
                    r += 1
                    continue
                }
                k += 1
                r += 1
            }
        }
        let mutable reg_list = ([EndReg])::with_capacity(k)
        {
            let mutable r = 0 as Register_inner
            while r < s.num_regs {
                let v = s.regs[r].v
                if v == nil {
                    r += 1
                    continue
                }
                reg_list = reg_list.appending(EndReg { r: r, v: v, c: s.regs[r].c })
                r += 1
            }
        }
        s.end_regs[b.id] = reg_list
        if check_enabled {
            reg_val_live_set.clear()
            if s.live != nil {
                for x in s.live[b.id] {
                    reg_val_live_set.add(x.id)
                }
            }
            {
                let mutable r = 0 as Register_inner
                while r < s.num_regs {
                    let v = s.regs[r].v
                    if v == nil {
                        r += 1
                        continue
                    }
                    if not reg_val_live_set.contains(v.id) {
                        s.f.fatalf("val %s is in reg but not live at end of %s", v, b)
                    }
                    r += 1
                }
            }
        }
        if s.live != nil {
            for e in s.live[b.id] {
                let vi = &s.values[e.id]
                if not vi.regs.empty() {
                    continue
                }
                if vi.rematerializeable {
                    continue
                }
                if s.f.pass.debug > REG_DEBUG {
                    fmt::printf("live-at-end spill for %s at %s\n", s.orig[e.id], b)
                }
                let spill = s.make_spill(s.orig[e.id], b)
                s.spill_live[b.id] = s.spill_live[b.id].appending(spill.id)
            }
            for e in s.live[b.id] {
                let mutable u = s.values[e.id].uses
                if u == nil {
                    f.fatalf("live at end, no uses v%d", e.id)
                }
                if u.next != nil {
                    f.fatalf("live at end, too many uses v%d", e.id)
                }
                s.values[e.id].uses = nil
                u.next = s.free_use_records
                s.free_use_records = u
            }
        }
        {
            let c = count_regs(s.start_regs_mask)
            if c != s.start_regs[b.id].length() {
                let mutable regs = ([StartReg])::with_capacity(c)
                for sr in s.start_regs[b.id] {
                    if not s.start_regs_mask.has_reg(sr.r) {
                        continue
                    }
                    regs = regs.appending(sr)
                }
                s.start_regs[b.id] = regs
            }
        }
    }
    s.place_spills()
    let stacklive = stackalloc(s.f, s.spill_live)
    s.shuffle(stacklive)
    loop {
        let mutable progress = false
        for (c, used) in s.copies {
            if not used and c.uses == 0 {
                if s.f.pass.debug > REG_DEBUG {
                    fmt::printf("delete copied value %s\n", c.long_string())
                }
                c.reset_args()
                f.free_value(c)
                s.copies.remove(c)
                progress = true
            }
        }
        if not progress {
            break
        }
    }
    for b in s.visit_order {
        let mutable i = 0
        for v in b.values {
            if v.op == OP_INVALID {
                continue
            }
            b.values[i] = v
            i += 1
        }
        b.values = b.values[..<i]
    }
}

function (s: &RegAllocState).place_spills() {
    let must_be_first = function(op: Op) -> boolean {
        return op.is_lowered_get_closure_ptr() or op == OP_PHI or op == OP_ARG_INT_REG or op == OP_ARG_FLOAT_REG
    }
    let mutable start = ({ID: [&Value]})::new()
    let mutable after = ({ID: [&Value]})::new()
    for i in 0..<s.values.length() {
        let vi = s.values[i]
        let mutable spill = vi.spill
        if spill == nil {
            continue
        }
        if spill.block != nil {
            continue
        }
        let v = s.orig[i]
        if v == nil {
            panic(fmt::errorf("nil v, s.orig[%d], vi = %v, spill = %s", i, vi, spill.long_string()))
        }
        let mutable best = v.block
        let mutable best_arg = v
        let mutable best_depth: int16 = 0
        if s.loopnest != nil and s.loopnest.b2l[best.id] != nil {
            best_depth = s.loopnest.b2l[best.id].depth
        }
        let mutable b = best
        const MAX_SPILL_SEARCH = 100
        {
            let mutable i = 0
            while i < MAX_SPILL_SEARCH {
                let p = b
                b = nil
                {
                    let mutable c = s.sdom.child(p)
                    while c != nil and i < MAX_SPILL_SEARCH {
                        if s.sdom[c.id].entry_field <= vi.restore_min and s.sdom[c.id].exit_field >= vi.restore_max {
                            b = c
                            break
                        }
                        (c, i) = (s.sdom.sibling(c), i + 1)
                    }
                }
                if b == nil {
                    break
                }
                let mutable depth: int16 = 0
                if s.loopnest != nil and s.loopnest.b2l[b.id] != nil {
                    depth = s.loopnest.b2l[b.id].depth
                }
                if depth > best_depth {
                    i += 1
                    continue
                }
                if b.preds.length() == 1 {
                    for e in s.end_regs[b.preds[0].b.id] {
                        if e.v == v {
                            best = b
                            best_arg = e.c
                            best_depth = depth
                            break
                        }
                    }
                } else {
                    for e in s.start_regs[b.id] {
                        if e.v == v {
                            best = b
                            best_arg = e.c
                            best_depth = depth
                            break
                        }
                    }
                }
                i += 1
            }
        }
        spill.block = best
        spill.add_arg(best_arg)
        if best == v.block and not must_be_first(v.op) {
            after[v.id] = after[v.id].appending(spill)
        } else {
            start[best.id] = start[best.id].appending(spill)
        }
    }
    let mutable old_sched: [&Value] = nil
    for b in s.visit_order {
        let mutable nfirst = 0
        for v in b.values {
            if not must_be_first(v.op) {
                break
            }
            nfirst += 1
        }
        old_sched = old_sched[..<0].extend(b.values[nfirst..])
        b.values = b.values[..<nfirst]
        b.values = b.values.extend(start[b.id])
        for v in old_sched {
            b.values = b.values.appending(v)
            b.values = b.values.extend(after[v.id])
        }
    }
}

// RegAllocState.shuffle fixes up all the merge edges (those going into blocks of indegree > 1).
function (mutable s: &RegAllocState).shuffle(stacklive: [[ID]]) {
    let mutable e = EdgeState {}
    e.s = s
    e.cache = ({ID: [&Value]})::new()
    e.contents = ({Location: ContentRecord})::new()
    if s.f.pass.debug > REG_DEBUG {
        fmt::printf("shuffle %s\n", s.f.name)
        fmt::println(s.f.string())
    }
    for b in s.visit_order {
        if b.preds.length() <= 1 {
            continue
        }
        e.b = b
        for (i, edge) in b.preds {
            let p = edge.b
            e.p = p
            e.setup(i, s.end_regs[p.id], s.start_regs[b.id], stacklive[p.id])
            e.process()
        }
    }
    if s.f.pass.debug > REG_DEBUG {
        fmt::printf("post shuffle %s\n", s.f.name)
        fmt::println(s.f.string())
    }
}

struct EdgeState {
    s: &RegAllocState,
    p: &Block,
    b: &Block,
    cache: {ID: [&Value]},
    cached_vals: [ID],
    contents: {Location: ContentRecord},
    destinations: [DstRecord],
    extra: [DstRecord],
    used_regs: RegMask,
    unique_regs: RegMask,
    final_regs: RegMask,
    rematerializeable_regs: RegMask,
}

struct ContentRecord {
    vid: ID,
    c: &Value,
    final: boolean,
    pos: src::XPos,
}

struct DstRecord {
    loc: Location,
    vid: ID,
    splice: &&Value,
    pos: src::XPos,
}

// EdgeState.setup initializes the edge state for shuffling.
function (mutable e: &EdgeState).setup(idx: integer, src_reg: [EndReg], dst_reg: [StartReg], stacklive: [ID]) {
    if e.s.f.pass.debug > REG_DEBUG {
        fmt::printf("edge %s->%s\n", e.p, e.b)
    }
    e.cache.clear()
    e.cached_vals = e.cached_vals[..<0]
    e.contents.clear()
    e.used_regs = RegMask {}
    e.unique_regs = RegMask {}
    e.final_regs = RegMask {}
    e.rematerializeable_regs = RegMask {}
    for x in src_reg {
        e.set(&e.s.registers[x.r], x.v.id, x.c, false, src::no_x_pos)
    }
    for spill_id in stacklive {
        let v = e.s.orig[spill_id]
        let spill = e.s.values[v.id].spill
        if not e.s.sdom.is_ancestor_eq(spill.block, e.p) {
            continue
        }
        e.set(e.s.f.get_home(spill_id), v.id, spill, false, src::no_x_pos)
    }
    let mutable dsts = e.destinations[..<0]
    for x in dst_reg {
        dsts = dsts.appending(DstRecord { loc: &e.s.registers[x.r], vid: x.v.id, splice: nil, pos: x.pos })
    }
    for v in e.b.values {
        if v.op != OP_PHI {
            break
        }
        let loc = e.s.f.get_home(v.id)
        if loc == nil {
            continue
        }
        dsts = dsts.appending(DstRecord { loc: loc, vid: v.args[idx].id, splice: &v.args[idx], pos: v.pos })
    }
    e.destinations = dsts
    if e.s.f.pass.debug > REG_DEBUG {
        for vid in e.cached_vals {
            let a = e.cache[vid]
            for c in a {
                fmt::printf("src %s: v%d cache=%s\n", e.s.f.get_home(c.id), vid, c)
            }
        }
        for d in e.destinations {
            fmt::printf("dst %s: v%d\n", d.loc, d.vid)
        }
    }
}

// EdgeState.process generates code to move all the values to the right destination locations.
function (mutable e: &EdgeState).process() {
    let mutable dsts = e.destinations
    while dsts.length() > 0 {
        let mutable i = 0
        for d in dsts {
            if not e.process_dest(d.loc, d.vid, d.splice, d.pos) {
                dsts[i] = d
                i += 1
            }
        }
        if i < dsts.length() {
            dsts = dsts[..<i]
            dsts = dsts.extend(e.extra)
            e.extra = e.extra[..<0]
            continue
        }
        let d = dsts[0]
        let loc = d.loc
        let vid = e.contents[loc].vid
        let mutable c = e.contents[loc].c
        let r = e.find_reg_for(c.type)
        if e.s.f.pass.debug > REG_DEBUG {
            fmt::printf("breaking cycle with v%d in %s:%s\n", vid, loc, c)
        }
        e.erase(r)
        let pos = d.pos.with_not_stmt()
        {
            let (_, is_reg) = try_as<&Register>(loc)
            if is_reg {
                c = e.p.new_value1(pos, OP_COPY, c.type, c)
            } else {
                c = e.p.new_value1(pos, OP_LOAD_REG, c.type, c)
            }
        }
        e.set(r, vid, c, false, pos)
        if c.op == OP_LOAD_REG and e.s.is_g_reg((assert_as<&Register>(r)).num as Register_inner) {
            e.s.f.fatalf("process.OpLoadReg targeting g: " + c.long_string())
        }
    }
}

// EdgeState.process_dest generates code to put value vid into location loc. Returns true
// if progress was made.
function (mutable e: &EdgeState).process_dest(loc: Location, vid: ID, mutable splice: &&Value, mutable pos: src::XPos) -> boolean {
    pos = pos.with_not_stmt()
    let mutable occupant = e.contents[loc]
    if occupant.vid == vid {
        e.contents[loc] = ContentRecord { vid: vid, c: occupant.c, final: true, pos: pos }
        if splice != nil {
            (*splice).uses -= 1
            *splice = occupant.c
            occupant.c.uses += 1
        }
        {
            let (_, ok) = e.s.copies[occupant.c]
            if ok {
                e.s.copies[occupant.c] = true
            }
        }
        return true
    }
    if e.cache[occupant.vid].length() == 1 and not e.s.values[occupant.vid].rematerializeable and not opcode_table[e.s.orig[occupant.vid].op].fixed_reg {
        return false
    }
    let mutable v = e.s.orig[vid]
    let mutable c: &Value = nil
    let mutable src: Location = nil
    if e.s.f.pass.debug > REG_DEBUG {
        fmt::printf("moving v%d to %s\n", vid, loc)
        fmt::printf("sources of v%d:", vid)
    }
    if opcode_table[v.op].fixed_reg {
        c = v
        src = e.s.f.get_home(v.id)
    } else {
        for w in e.cache[vid] {
            let h = e.s.f.get_home(w.id)
            if e.s.f.pass.debug > REG_DEBUG {
                fmt::printf(" %s:%s", h, w)
            }
            let (_, isreg) = try_as<&Register>(h)
            if src == nil or isreg {
                c = w
                src = h
            }
        }
    }
    if e.s.f.pass.debug > REG_DEBUG {
        if src != nil {
            fmt::printf(" [use %s]\n", src)
        } else {
            fmt::printf(" [no source]\n")
        }
    }
    let (_, dst_reg) = try_as<&Register>(loc)
    e.erase(loc)
    let mutable x: &Value = nil
    if c == nil or e.s.values[vid].rematerializeable {
        if not e.s.values[vid].rematerializeable {
            e.s.f.fatalf("can't find source for %s->%s: %s\n", e.p, e.b, v.long_string())
        }
        if dst_reg {
            if not e.s.regspec(v).outputs[0].regs.has_reg((assert_as<&Register>(loc)).num as Register_inner) {
                let (_, src_reg) = try_as<&Register>(src)
                if src_reg {
                    x = e.p.new_value1(pos, OP_COPY, c.type, c)
                } else {
                    x = v.copy_into(e.p)
                    let r = e.find_reg_for(x.type)
                    e.erase(r)
                    e.set(r, vid, x, false, pos)
                    x = e.p.new_value1(pos, OP_COPY, x.type, x)
                }
            } else {
                x = v.copy_into(e.p)
            }
        } else {
            let r = e.find_reg_for(v.type)
            e.erase(r)
            x = v.copy_into_with_x_pos(e.p, pos)
            e.set(r, vid, x, false, pos)
            x = e.p.new_value1(pos, OP_STORE_REG, (assert_as<LocalSlot>(loc)).type, x)
        }
    } else {
        let (_, src_reg) = try_as<&Register>(src)
        if src_reg {
            if dst_reg {
                x = e.p.new_value1(pos, OP_COPY, c.type, c)
            } else {
                x = e.p.new_value1(pos, OP_STORE_REG, (assert_as<LocalSlot>(loc)).type, c)
            }
        } else {
            if dst_reg {
                x = e.p.new_value1(pos, OP_LOAD_REG, c.type, c)
            } else {
                let r = e.find_reg_for(c.type)
                e.erase(r)
                let t = e.p.new_value1(pos, OP_LOAD_REG, c.type, c)
                e.set(r, vid, t, false, pos)
                x = e.p.new_value1(pos, OP_STORE_REG, (assert_as<LocalSlot>(loc)).type, t)
            }
        }
    }
    e.set(loc, vid, x, true, pos)
    if x.op == OP_LOAD_REG and e.s.is_g_reg((assert_as<&Register>(loc)).num as Register_inner) {
        e.s.f.fatalf("processDest.OpLoadReg targeting g: " + x.long_string())
    }
    if splice != nil {
        (*splice).uses -= 1
        *splice = x
        x.uses += 1
    }
    return true
}

// EdgeState.set changes the contents of location loc to hold the given value and its cached representative.
function (mutable e: &EdgeState).set(loc: Location, vid: ID, mutable c: &Value, final: boolean, pos: src::XPos) {
    e.s.f.set_home(c, loc)
    e.contents[loc] = ContentRecord { vid: vid, c: c, final: final, pos: pos }
    let mutable a = e.cache[vid]
    if a.length() == 0 {
        e.cached_vals = e.cached_vals.appending(vid)
    }
    a = a.appending(c)
    e.cache[vid] = a
    {
        let (r, ok) = try_as<&Register>(loc)
        if ok {
            if e.used_regs.has_reg(r.num as Register_inner) {
                e.s.f.fatalf("%v is already set (v%d/%v)", r, vid, c)
            }
            e.used_regs = e.used_regs.add_reg(r.num as Register_inner)
            if final {
                e.final_regs = e.final_regs.add_reg(r.num as Register_inner)
            }
            if a.length() == 1 {
                e.unique_regs = e.unique_regs.add_reg(r.num as Register_inner)
            }
            if a.length() == 2 {
                {
                    let (t, ok) = try_as<&Register>(e.s.f.get_home(a[0].id))
                    if ok {
                        e.unique_regs = e.unique_regs.remove_reg(t.num as Register_inner)
                    }
                }
            }
            if e.s.values[vid].rematerializeable {
                e.rematerializeable_regs = e.rematerializeable_regs.add_reg(r.num as Register_inner)
            }
        }
    }
    if e.s.f.pass.debug > REG_DEBUG {
        fmt::printf("%s\n", c.long_string())
        fmt::printf("v%d now available in %s:%s\n", vid, loc, c)
    }
}

// EdgeState.erase removes any user of loc.
function (mutable e: &EdgeState).erase(loc: Location) {
    let cr = e.contents[loc]
    if cr.c == nil {
        return
    }
    let vid = cr.vid
    if cr.final {
        e.extra = e.extra.appending(DstRecord { loc: loc, vid: cr.vid, splice: nil, pos: cr.pos })
    }
    let mutable a = e.cache[vid]
    for (i, c) in a {
        if e.s.f.get_home(c.id) == loc {
            if e.s.f.pass.debug > REG_DEBUG {
                fmt::printf("v%d no longer available in %s:%s\n", vid, loc, c)
            }
            (a[i], a) = (a[a.length() - 1], a[..<a.length() - 1])
            break
        }
    }
    e.cache[vid] = a
    {
        let (r, ok) = try_as<&Register>(loc)
        if ok {
            e.used_regs = e.used_regs.remove_reg(r.num as Register_inner)
            if cr.final {
                e.final_regs = e.final_regs.remove_reg(r.num as Register_inner)
            }
            e.rematerializeable_regs = e.rematerializeable_regs.remove_reg(r.num as Register_inner)
        }
    }
    if a.length() == 1 {
        {
            let (r, ok) = try_as<&Register>(e.s.f.get_home(a[0].id))
            if ok {
                e.unique_regs = e.unique_regs.add_reg(r.num as Register_inner)
            }
        }
    }
}

// EdgeState.find_reg_for finds a register we can use to make a temp copy of type typ.
function (mutable e: &EdgeState).find_reg_for(typ: &types::Type) -> Location {
    let m = e.s.compat_regs(typ)
    let mutable x = m.minus(e.used_regs)
    if not x.empty() {
        return &e.s.registers[e.s.pick_reg(x)]
    }
    x = m.minus(e.unique_regs).minus(e.final_regs)
    if not x.empty() {
        return &e.s.registers[e.s.pick_reg(x)]
    }
    x = m.minus(e.unique_regs)
    if not x.empty() {
        return &e.s.registers[e.s.pick_reg(x)]
    }
    x = m.intersect(e.rematerializeable_regs)
    if not x.empty() {
        return &e.s.registers[e.s.pick_reg(x)]
    }
    for vid in e.cached_vals {
        let a = e.cache[vid]
        for c in a {
            {
                let (r, ok) = try_as<&Register>(e.s.f.get_home(c.id))
                if ok and m.has_reg(r.num as Register_inner) {
                    if not c.rematerializeable() {
                        let mutable x = e.p.new_value1(c.pos, OP_STORE_REG, c.type, c)
                        let t = LocalSlot { n: e.s.f.new_local(c.pos, c.type), type: c.type }
                        e.set(t, vid, x, false, c.pos)
                        if e.s.f.pass.debug > REG_DEBUG {
                            fmt::printf("  SPILL %s->%s %s\n", r, t, x.long_string())
                        }
                    }
                    return r
                }
            }
        }
    }
    fmt::printf("m:%d unique:%d final:%d rematerializable:%d\n", m, e.unique_regs, e.final_regs, e.rematerializeable_regs)
    for vid in e.cached_vals {
        let a = e.cache[vid]
        for c in a {
            fmt::printf("v%d: %s %s\n", vid, c, e.s.f.get_home(c.id))
        }
    }
    e.s.f.fatalf("can't find empty register on edge %s->%s", e.p, e.b)
    return nil
}

// Value.rematerializeable reports whether the register allocator should recompute
// a value instead of spilling/restoring it.
function (v: &Value).rematerializeable() -> boolean {
    if not opcode_table[v.op].rematerializeable {
        return false
    }
    for a in v.args {
        if not opcode_table[a.op].fixed_reg {
            return false
        }
    }
    return true
}

struct LiveInfo {
    export id: ID,
    dist: int32,
    pos: src::XPos,
}

// RegAllocState.compute_live computes a map from block ID to a list of value IDs live at the end
// of that block. Together with the value ID is a count of how many instructions
// to the next use of that value. The resulting map is stored in s.live.
function (mutable s: &RegAllocState).compute_live() {
    let mutable f = s.f
    if f.blocks.length() == 1 {
        return
    }
    let po = f.postorder_inner()
    s.live = ([[LiveInfo]])::with_length(f.num_blocks())
    s.desired = ([DesiredState])::with_length(f.num_blocks())
    s.loopnest = f.loopnest()
    let mutable remat_i_ds = ([ID])::with_capacity(64)
    let mutable live = f.new_sparse_map_pos(f.num_values())
    defer f.ret_sparse_map_pos(live)
    let mutable t = f.new_sparse_map_pos(f.num_values())
    defer f.ret_sparse_map_pos(t)
    s.loopnest.compute_unavoidable_calls()
    let mutable loop_live_in: {&Loop: [LiveInfo]} = nil
    let mutable num_calls: [int32] = nil
    if s.loopnest.loops.length() > 0 and not s.loopnest.has_irreducible {
        loop_live_in = ({&Loop: [LiveInfo]})::new()
        num_calls = f.cache.alloc_int32_slice(f.num_blocks())
        defer f.cache.free_int32_slice(num_calls)
    }
    loop {
        let mutable changed = false
        for b in po {
            live.clear()
            for e in s.live[b.id] {
                live.set(e.id, e.dist, e.pos)
            }
            let mutable update = false
            for e in b.succs {
                let succ = e.b
                let delta = branch_distance(b, succ)
                for v in succ.values {
                    if v.op != OP_PHI {
                        break
                    }
                    let arg = v.args[e.i]
                    if s.values[arg.id].need_reg and (not live.contains(arg.id) or delta < live.get(arg.id)) {
                        live.set(arg.id, delta, v.pos)
                        update = true
                    }
                }
            }
            if update {
                s.live[b.id] = update_live(live, s.live[b.id])
            }
            let mutable c = live.contents()
            for i in 0..<c.length() {
                c[i].val += b.values.length() as int32
            }
            for c in b.control_values() {
                if s.values[c.id].need_reg {
                    live.set(c.id, b.values.length() as int32, b.pos)
                }
            }
            {
                let mutable i = b.values.length() - 1
                while i >= 0 {
                    let v = b.values[i]
                    live.remove(v.id)
                    if v.op == OP_PHI {
                        i -= 1
                        continue
                    }
                    if opcode_table[v.op].call {
                        if num_calls != nil {
                            num_calls[b.id] += 1
                        }
                        remat_i_ds = remat_i_ds[..<0]
                        let mutable c = live.contents()
                        for i in 0..<c.length() {
                            c[i].val += UNLIKELY_DISTANCE
                            let vid = c[i].key
                            if s.values[vid].rematerializeable {
                                remat_i_ds = remat_i_ds.appending(vid)
                            }
                        }
                        for r in remat_i_ds {
                            live.remove(r)
                        }
                    }
                    for a in v.args {
                        if s.values[a.id].need_reg {
                            live.set(a.id, i as int32, v.pos)
                        }
                    }
                    i -= 1
                }
            }
            if loop_live_in != nil {
                let loop_count = s.loopnest.b2l[b.id]
                if loop_count != nil and loop_count.header.id == b.id {
                    loop_live_in[loop_count] = update_live(live, nil)
                }
            }
            for e in b.preds {
                let p = e.b
                let delta = branch_distance(p, b)
                t.clear()
                for e in s.live[p.id] {
                    t.set(e.id, e.dist, e.pos)
                }
                let mutable update = false
                for e in live.contents() {
                    let d = e.val + delta
                    if not t.contains(e.key) or d < t.get(e.key) {
                        update = true
                        t.set(e.key, d, e.pos)
                    }
                }
                if not update {
                    continue
                }
                s.live[p.id] = update_live(t, s.live[p.id])
                changed = true
            }
        }
        if not changed {
            break
        }
        if loop_live_in != nil {
            break
        }
        if s.loopnest.loops.length() == 0 {
            break
        }
    }
    if f.pass.debug > REG_DEBUG {
        s.debug_print_live("after dfs walk", f, s.live, s.desired)
    }
    if loop_live_in == nil {
        s.compute_desired()
        return
    }
    let loops = slices::clone(s.loopnest.loops)
    slices::sort_func(loops, function(a: &Loop, b: &Loop) -> integer {
        return cmp::compare(a.depth, b.depth)
    })
    let mutable loopset = f.new_sparse_map_pos(f.num_values())
    defer f.ret_sparse_map_pos(loopset)
    for loop_count in loops {
        if loop_count.outer == nil {
            continue
        }
        let livein = loop_live_in[loop_count]
        loopset.clear()
        for l in livein {
            loopset.set(l.id, l.dist, l.pos)
        }
        let mutable update = false
        for l in loop_live_in[loop_count.outer] {
            if not loopset.contains(l.id) {
                loopset.set(l.id, l.dist, l.pos)
                update = true
            }
        }
        if update {
            loop_live_in[loop_count] = update_live(loopset, livein)
        }
    }
    // UNKNOWN_DISTANCE is a sentinel value for when we know a variable
    // is live at any given block, but we do not yet know how far until it's next
    // use. The distance will be computed later.
    const UNKNOWN_DISTANCE = -1
    for b in po {
        let loop_count = s.loopnest.b2l[b.id]
        if loop_count == nil {
            continue
        }
        let header_live = loop_live_in[loop_count]
        loopset.clear()
        for l in s.live[b.id] {
            loopset.set(l.id, l.dist, l.pos)
        }
        let mutable update = false
        for l in header_live {
            if not loopset.contains(l.id) {
                loopset.set(l.id, UNKNOWN_DISTANCE, src::no_x_pos)
                update = true
            }
        }
        if update {
            s.live[b.id] = update_live(loopset, s.live[b.id])
        }
    }
    if f.pass.debug > REG_DEBUG {
        s.debug_print_live("after live loop prop", f, s.live, s.desired)
    }
    let mutable unfinished_blocks = f.cache.alloc_block_slice(po.length())
    defer f.cache.free_block_slice(unfinished_blocks)
    unfinished_blocks.copy_from(po)
    while unfinished_blocks.length() > 0 {
        let mutable n = 0
        for b in unfinished_blocks {
            live.clear()
            let mutable unfinished_values = 0
            for l in s.live[b.id] {
                if l.dist == UNKNOWN_DISTANCE {
                    unfinished_values += 1
                }
                live.set(l.id, l.dist, l.pos)
            }
            let mutable update = false
            for e in b.succs {
                let succ = e.b
                for l in s.live[succ.id] {
                    if not live.contains(l.id) or l.dist == UNKNOWN_DISTANCE {
                        continue
                    }
                    let mutable dist = (succ.values.length() as int32) + l.dist + branch_distance(b, succ)
                    dist += num_calls[succ.id] * UNLIKELY_DISTANCE
                    let val = live.get(l.id)
                    when {
                        val == UNKNOWN_DISTANCE => {
                            unfinished_values -= 1
                            {
                                update = true
                                live.set(l.id, dist, l.pos)
                            }
                        }
                        dist < val => {
                            update = true
                            live.set(l.id, dist, l.pos)
                        }
                    }
                }
            }
            if update {
                s.live[b.id] = update_live(live, s.live[b.id])
            }
            if unfinished_values > 0 {
                unfinished_blocks[n] = b
                n += 1
            }
        }
        unfinished_blocks = unfinished_blocks[..<n]
    }
    for b in f.blocks {
        slices::sort_func(s.live[b.id], function(a: LiveInfo, b: LiveInfo) -> integer {
            if a.dist != b.dist {
                return cmp::compare(a.dist, b.dist)
            }
            return cmp::compare(a.id, b.id)
        })
    }
    s.compute_desired()
    if f.pass.debug > REG_DEBUG {
        s.debug_print_live("final", f, s.live, s.desired)
    }
}

// RegAllocState.compute_desired computes the desired register information at the end of each block.
// It is essentially a liveness analysis on machine registers instead of SSA values
// The desired register information is stored in s.desired.
function (mutable s: &RegAllocState).compute_desired() {
    let mutable desired = DesiredState {}
    let mutable f = s.f
    let po = f.postorder_inner()
    let mutable max_preds = 0
    for b in f.blocks {
        max_preds = max(max_preds, b.preds.length())
    }
    let mutable phi_prefs = ([DesiredState])::with_length(max_preds)
    loop {
        let mutable changed = false
        for b in po {
            desired.copy(&s.desired[b.id])
            for i in 0..<b.preds.length() {
                phi_prefs[i].reset()
            }
            let mutable header_loop: &Loop = nil
            {
                let l = s.loopnest.b2l[b.id]
                if l != nil and l.header == b {
                    header_loop = l
                }
            }
            let mutable i = b.values.length() - 1
            while i >= 0 {
                let v = b.values[i]
                if v.op == OP_PHI {
                    break
                }
                let prefs = desired.remove(v.id)
                let regspec = s.regspec(v)
                desired.clobber(regspec.clobbers)
                for j in regspec.inputs {
                    if count_regs(j.regs) != 1 {
                        continue
                    }
                    desired.clobber(j.regs)
                    desired.add(v.args[j.idx].id, s.pick_reg(j.regs))
                }
                if opcode_table[v.op].result_in_arg0 or v.op == OP_AMD64_ADD_QCONST or v.op == OP_AMD64_ADD_LCONST or v.op == OP_SELECT0 {
                    if opcode_table[v.op].commutative {
                        desired.add_list(v.args[1].id, prefs)
                    }
                    desired.add_list(v.args[0].id, prefs)
                }
                i -= 1
            }
            while i >= 0 {
                let v = b.values[i]
                let prefs = desired.remove(v.id)
                if prefs[0] == NO_REGISTER {
                    i -= 1
                    continue
                }
                for r in prefs {
                    if r != NO_REGISTER {
                        desired.avoid = desired.avoid.minus(reg_mask_at(r))
                    }
                }
                for (pidx, a) in v.args {
                    if header_loop != nil and s.loopnest.b2l[b.preds[pidx].b.id] == header_loop {
                        continue
                    }
                    phi_prefs[pidx].add_list(a.id, prefs)
                }
                i -= 1
            }
            for (pidx, e) in b.preds {
                let p = e.b
                changed = s.desired[p.id].merge(&desired) or changed
                changed = s.desired[p.id].merge(&phi_prefs[pidx]) or changed
            }
        }
        if not changed or (not s.loopnest.has_irreducible and s.loopnest.loops.length() == 0) {
            break
        }
    }
}

//go:linkname update_live cmd/compile/internal/ssa.updateLive
// update_live updates a given liveInfo slice with the contents of t
function update_live(mutable t: &SparseMapPos, mutable live: [LiveInfo]) -> [LiveInfo] {
    live = live[..<0]
    if live.capacity() < t.size() {
        live = ([LiveInfo])::with_capacity(t.size())
    }
    for e in t.contents() {
        live = live.appending(LiveInfo { id: e.key, dist: e.val, pos: e.pos })
    }
    return live
}

//go:linkname branch_distance cmd/compile/internal/ssa.branchDistance
// branch_distance calculates the distance between a block and a
// successor in pseudo-instructions. This is used to indicate
// likeliness
function branch_distance(b: &Block, s: &Block) -> int32 {
    if b.succs.length() == 2 {
        if (b.succs[0].b == s and b.likely == BRANCH_LIKELY) or (b.succs[1].b == s and b.likely == BRANCH_UNLIKELY) {
            return LIKELY_DISTANCE
        }
        if (b.succs[0].b == s and b.likely == BRANCH_UNLIKELY) or (b.succs[1].b == s and b.likely == BRANCH_LIKELY) {
            return UNLIKELY_DISTANCE
        }
    }
    return NORMAL_DISTANCE
}

function (mutable s: &RegAllocState).debug_print_live(stage: string, f: &Func, live: [[LiveInfo]], mutable desired: [DesiredState]) {
    fmt::printf("%s: live values at end of each block: %s\n", stage, f.name)
    for b in f.blocks {
        s.debug_print_live_block(b, live[b.id], &desired[b.id])
    }
}

function (mutable s: &RegAllocState).debug_print_live_block(b: &Block, live: [LiveInfo], desired: &DesiredState) {
    fmt::printf("  %s:", b)
    slices::sort_func(live, function(a: LiveInfo, b: LiveInfo) -> integer {
        return cmp::compare(a.id, b.id)
    })
    for x in live {
        fmt::printf(" v%d(%d)", x.id, x.dist)
        for e in desired.entries {
            if e.id != x.id {
                continue
            }
            fmt::printf("[")
            let mutable first = true
            for r in e.regs {
                if r == NO_REGISTER {
                    continue
                }
                if not first {
                    fmt::printf(",")
                }
                fmt::print(&s.registers[r])
                first = false
            }
            fmt::printf("]")
        }
    }
    {
        let avoid = desired.avoid
        if not avoid.empty() {
            fmt::printf(" avoid=%v", s.reg_mask_string(avoid))
        }
    }
    fmt::println()
}

// A desiredState represents desired register assignments.
struct DesiredState {
    entries: [DesiredStateEntry],
    avoid: RegMask,
}

struct DesiredStateEntry {
    export id: ID,
    regs: [Register_inner; 4],
}

// DesiredState.get returns a list of desired registers for value vid.
function (d: &DesiredState).get(vid: ID) -> [Register_inner; 4] {
    for e in d.entries {
        if e.id == vid {
            return e.regs
        }
    }
    return ([Register_inner; 4]) { NO_REGISTER, NO_REGISTER, NO_REGISTER, NO_REGISTER }
}

// DesiredState.add records that we'd like value vid to be in register r.
function (mutable d: &DesiredState).add(vid: ID, r: Register_inner) {
    d.avoid = d.avoid.add_reg(r)
    for i in 0..<d.entries.length() {
        let mutable e = &d.entries[i]
        if e.id != vid {
            continue
        }
        if e.regs[0] == r {
            return
        }
        {
            let mutable j = 1
            while j < e.regs.length() {
                if e.regs[j] == r {
                    e.regs[1..].copy_from(e.regs[..<j])
                    e.regs[0] = r
                    return
                }
                j += 1
            }
        }
        e.regs[1..].copy_from(e.regs[..])
        e.regs[0] = r
        return
    }
    d.entries = d.entries.appending(DesiredStateEntry { id: vid, regs: ([Register_inner; 4]) { r, NO_REGISTER, NO_REGISTER, NO_REGISTER } })
}

function (mutable d: &DesiredState).add_list(vid: ID, regs: [Register_inner; 4]) {
    {
        let mutable i = regs.length() - 1
        while i >= 0 {
            let r = regs[i]
            if r != NO_REGISTER {
                d.add(vid, r)
            }
            i -= 1
        }
    }
}

// DesiredState.clobber erases any desired registers in the set m.
function (mutable d: &DesiredState).clobber(m: RegMask) {
    {
        let mutable i = 0
        while i < d.entries.length() {
            let mutable e = &d.entries[i]
            let mutable j = 0
            for r in e.regs {
                if r != NO_REGISTER and not m.has_reg(r) {
                    e.regs[j] = r
                    j += 1
                }
            }
            if j == 0 {
                d.entries[i] = d.entries[d.entries.length() - 1]
                d.entries = d.entries[..<d.entries.length() - 1]
                continue
            }
            while j < e.regs.length() {
                e.regs[j] = NO_REGISTER
                j += 1
            }
            i += 1
        }
    }
    d.avoid = d.avoid.minus(m)
}

// DesiredState.reset prepares d for re-use.
function (mutable d: &DesiredState).reset() {
    d.entries = d.entries[..<0]
    d.avoid = RegMask {}
}

// DesiredState.copy copies a desired state from another desiredState x.
function (mutable d: &DesiredState).copy(x: &DesiredState) {
    d.entries = d.entries[..<0].extend(x.entries)
    d.avoid = x.avoid
}

// DesiredState.remove removes the desired registers for vid and returns them.
function (mutable d: &DesiredState).remove(vid: ID) -> [Register_inner; 4] {
    for i in 0..<d.entries.length() {
        if d.entries[i].id == vid {
            let regs = d.entries[i].regs
            d.entries[i] = d.entries[d.entries.length() - 1]
            d.entries = d.entries[..<d.entries.length() - 1]
            return regs
        }
    }
    return ([Register_inner; 4]) { NO_REGISTER, NO_REGISTER, NO_REGISTER, NO_REGISTER }
}

// DesiredState.merge merges another desired state x into d. Returns whether the set has
// changed
function (mutable d: &DesiredState).merge(x: &DesiredState) -> boolean {
    let old_avoid = d.avoid
    d.avoid = d.avoid.union(x.avoid)
    for e in x.entries {
        d.add_list(e.id, e.regs)
    }
    return old_avoid != d.avoid
}

// Loopnest.compute_unavoidable_calls computes the containsUnavoidableCall fields in the loop nest.
function (loopnest: &Loopnest).compute_unavoidable_calls() {
    let mutable f = loopnest.f
    let mutable has_call = f.cache.alloc_bool_slice(f.num_blocks())
    defer f.cache.free_bool_slice(has_call)
    for b in f.blocks {
        if b.contains_call() {
            has_call[b.id] = true
        }
    }
    let mutable found = f.cache.alloc_sparse_set(f.num_blocks())
    defer f.cache.free_sparse_set(found)
    label 'loop_loop:
    for l in loopnest.loops {
        found.clear()
        let mutable tovisit = ([&Block])::with_capacity(8)
        tovisit = tovisit.appending(l.header)
        while tovisit.length() > 0 {
            let cur = tovisit[tovisit.length() - 1]
            tovisit = tovisit[..<tovisit.length() - 1]
            if has_call[cur.id] {
                continue
            }
            for s in cur.succs {
                let nb = s.block()
                if nb == l.header {
                    continue 'loop_loop
                }
                if found.contains(nb.id) {
                    continue
                }
                let nl = loopnest.b2l[nb.id]
                if nl == nil or (nl.depth <= l.depth and nl != l) {
                    continue
                }
                tovisit = tovisit.appending(nb)
                found.add(nb.id)
            }
        }
        l.contains_unavoidable_call = true
    }
}

function (b: &Block).contains_call() -> boolean {
    if b.kind == BLOCK_DEFER {
        return true
    }
    for v in b.values {
        if opcode_table[v.op].call {
            return true
        }
    }
    return false
}
