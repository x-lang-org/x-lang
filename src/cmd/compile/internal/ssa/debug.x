// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/debug.go
module ssa

import cmd.compile.internal.abi
import cmd.compile.internal.abt
import cmd.compile.internal.ir
import cmd.compile.internal.types
import cmd.internal.dwarf
import cmd.internal.obj
import cmd.internal.src
import cmp
import fmt
import internal.buildcfg
import math.bits
import slices
import strings
import unsafe as _

export type SlotID = int32

export type VarID = int32

// A FuncDebug contains all the debug information for the variables in a
// function. Variables are identified by their LocalSlot, which may be
// the result of decomposing a larger variable.
export struct FuncDebug {
    export slots: [LocalSlot],
    export vars: [&ir::Name],
    export var_slots: [[SlotID]],
    export location_lists: [[LocListEntry]],
    export reg_output_params: [&ir::Name],
    export opt_dcl: [&ir::Name],
    export entry_id: ID,
    export get_pc: (ID, ID) -> int64,
}

// LocListEntry represents a single entry in a location list.
// StartBlock/StartValue and EndBlock/EndValue are SSA coordinates
// that get resolved to PCs during final encoding.
export struct LocListEntry {
    export start_block: ID,
    export start_value: ID,
    export end_block: ID,
    export end_value: ID,
    export expr: [byte],
}

export struct BlockDebug {
    start_state: abt::T,
    end_state: abt::T,
    last_checked_time: int32,
    last_changed_time: int32,
    relevant: boolean,
    ever_processed: boolean,
}

// A liveSlot is a slot that's live in loc at entry/exit of a block.
struct LiveSlot {
    export var_loc: VarLoc,
}

function (self_recv: LiveSlot).absent() -> boolean {
    return self_recv.var_loc.absent()
}

function (self_recv: LiveSlot).intersect(other: VarLoc) -> VarLoc {
    return self_recv.var_loc.intersect(other)
}

function (self_recv: LiveSlot).on_stack() -> boolean {
    return self_recv.var_loc.stack_offset.on_stack()
}

function (self_recv: LiveSlot).stack_offset_value() -> int32 {
    return self_recv.var_loc.stack_offset.stack_offset_value()
}

export function (ls: &LiveSlot).string() -> string {
    return fmt::sprintf("0x%x.%d.%d", ls.var_loc.registers, ls.var_loc.stack_offset.stack_offset_value(), (ls.var_loc.stack_offset as int32) & 1)
}

// StackOffset encodes whether a value is on the stack and if so, where.
// It is a 31-bit integer followed by a presence flag at the low-order
// bit.
export type StackOffset = int32

function (s: StackOffset).on_stack() -> boolean {
    return s != 0
}

function (s: StackOffset).stack_offset_value() -> int32 {
    return (s as int32) >> 1
}

// StateAtPC is the current state of all variables at some point.
struct StateAtPC {
    slots: [VarLoc],
    registers: [[SlotID]],
}

// StateAtPC.reset fills state with the live variables from live.
function (mutable state: &StateAtPC).reset(mutable live: abt::T) {
    let mutable slots = state.slots
    let mutable registers = state.registers
    slots.clear()
    for i in 0..<registers.length() {
        registers[i] = registers[i][..<0]
    }
    {
        let mutable it = live.iterator()
        while not it.done() {
            let (k, d) = it.next()
            let live = assert_as<&LiveSlot>(d)
            slots[k] = live.var_loc
            if live.var_loc.registers == 0 {
                continue
            }
            let mutable mask = live.var_loc.registers as uint64
            loop {
                if mask == 0 {
                    break
                }
                let reg = bits::trailing_zeros64(mask) as uint8
                mask &= ~(1 << reg)
                registers[reg] = registers[reg].appending(k as SlotID)
            }
        }
    }
    (state.slots, state.registers) = (slots, registers)
}

export function (mutable s: &DebugState).loc_string(loc: VarLoc) -> string {
    if loc.absent() {
        return "<nil>"
    }
    let mutable storage: [string] = nil
    if loc.stack_offset.on_stack() {
        storage = storage.appending(fmt::sprintf("@%+d", loc.stack_offset.stack_offset_value()))
    }
    let mutable mask = loc.registers as uint64
    loop {
        if mask == 0 {
            break
        }
        let reg = bits::trailing_zeros64(mask) as uint8
        mask &= ~(1 << reg)
        storage = storage.appending(s.registers[reg].string())
    }
    return strings::join(storage, ",")
}

// A VarLoc describes the storage for part of a user variable.
export struct VarLoc {
    export registers: RegisterSet,
    export stack_offset: StackOffset,
}

function (self_recv: VarLoc).on_stack() -> boolean {
    return self_recv.stack_offset.on_stack()
}

function (self_recv: VarLoc).stack_offset_value() -> int32 {
    return self_recv.stack_offset.stack_offset_value()
}

function (loc: VarLoc).absent() -> boolean {
    return loc.registers == 0 and not loc.stack_offset.on_stack()
}

function (mutable loc: VarLoc).intersect(other: VarLoc) -> VarLoc {
    if not loc.stack_offset.on_stack() or not other.stack_offset.on_stack() or loc.stack_offset != other.stack_offset {
        loc.stack_offset = 0
    }
    loc.registers &= other.registers
    return loc
}

//go:linkname block_start cmd/compile/internal/ssa.BlockStart
export let block_start = &Value { id: -10000, op: OP_INVALID, aux: string_to_aux("BlockStart") }

//go:linkname block_end cmd/compile/internal/ssa.BlockEnd
export let block_end = &Value { id: -20000, op: OP_INVALID, aux: string_to_aux("BlockEnd") }

//go:linkname func_end cmd/compile/internal/ssa.FuncEnd
export let func_end = &Value { id: -30000, op: OP_INVALID, aux: string_to_aux("FuncEnd") }

// RegisterSet is a bitmap of registers, indexed by Register.num.
export type RegisterSet = uint64

// DebugState.logf prints debug-specific logging to stdout (always stdout) if the
// current function is tagged by GOSSAFUNC (for ssa output directed
// either to stdout or html).
function (s: &DebugState).logf(msg: string, args: [any]...) {
    if s.f.print_or_html_ssa {
        fmt::printf(msg, args...)
    }
}

struct DebugState {
    slots: [LocalSlot],
    vars: [&ir::Name],
    var_slots: [[SlotID]],
    lists: [[LocListEntry]],
    slot_vars: [VarID],
    f: &Func,
    logging_level: integer,
    converge_count: integer,
    registers: [Register],
    stack_offset: (LocalSlot) -> int32,
    ctxt: &obj::Link,
    value_names: [[SlotID]],
    current_state: StateAtPC,
    changed_vars: &SparseSet,
    changed_slots: &SparseSet,
    pending_entries: [PendingEntry],
    var_parts: {&ir::Name: [SlotID]},
    block_debug: [BlockDebug],
    pending_slot_locs: [VarLoc],
}

function (mutable state: &DebugState).initialize_cache(mutable f: &Func, num_vars: integer, num_slots: integer) {
    if state.block_debug.capacity() < f.num_blocks() {
        state.block_debug = ([BlockDebug])::with_length(f.num_blocks())
    } else {
        state.block_debug[..<f.num_blocks()].clear()
    }
    if state.value_names.capacity() < f.num_values() {
        let old = state.value_names
        state.value_names = ([[SlotID]])::with_length(f.num_values())
        state.value_names.copy_from(old)
    }
    let mutable vn = state.value_names[..<f.num_values()]
    for i in 0..<vn.length() {
        vn[i] = vn[i][..<0]
    }
    if state.current_state.slots.capacity() < num_slots {
        state.current_state.slots = ([VarLoc])::with_length(num_slots)
    } else {
        state.current_state.slots = state.current_state.slots[..<num_slots]
    }
    if state.current_state.registers.capacity() < state.registers.length() {
        state.current_state.registers = ([[SlotID]])::with_length(state.registers.length())
    } else {
        state.current_state.registers = state.current_state.registers[..<state.registers.length()]
    }
    state.changed_vars = new_sparse_set(num_vars)
    state.changed_slots = new_sparse_set(num_slots)
    let mutable num_pieces = 0
    for i in 0..<state.var_slots.length() {
        num_pieces += state.var_slots[i].length()
    }
    if state.pending_slot_locs.capacity() < num_pieces {
        state.pending_slot_locs = ([VarLoc])::with_length(num_pieces)
    } else {
        state.pending_slot_locs[..<num_pieces].clear()
    }
    if state.pending_entries.capacity() < num_vars {
        state.pending_entries = ([PendingEntry])::with_length(num_vars)
    }
    let mutable pe = state.pending_entries[..<num_vars]
    let mutable free_piece_idx = 0
    for (var_id, slots) in state.var_slots {
        pe[var_id] = PendingEntry { pieces: state.pending_slot_locs[free_piece_idx..<free_piece_idx + slots.length()] }
        free_piece_idx += slots.length()
    }
    state.pending_entries = pe
    if state.lists.capacity() < num_vars {
        state.lists = ([[LocListEntry]])::with_length(num_vars)
    } else {
        state.lists = state.lists[..<num_vars]
        state.lists.clear()
    }
}

function (mutable state: &DebugState).alloc_block(b: &Block) -> &BlockDebug {
    return &state.block_debug[b.id]
}

function (mutable s: &DebugState).block_end_state_string(b: &BlockDebug) -> string {
    let mutable end_state = StateAtPC { slots: ([VarLoc])::with_length(s.slots.length()), registers: ([[SlotID]])::with_length(s.registers.length()) }
    end_state.reset(b.end_state)
    return s.state_string(end_state)
}

function (mutable s: &DebugState).state_string(state: StateAtPC) -> string {
    let mutable strs: [string] = nil
    for (slot_id, loc) in state.slots {
        if not loc.absent() {
            strs = strs.appending(fmt::sprintf("\t%v = %v\n", s.slots[slot_id], s.loc_string(loc)))
        }
    }
    strs = strs.appending("\n")
    for (reg, slots) in state.registers {
        if slots.length() != 0 {
            let mutable slot_strs: [string] = nil
            for slot in slots {
                slot_strs = slot_strs.appending(s.slots[slot].string())
            }
            strs = strs.appending(fmt::sprintf("\t%v = %v\n", &s.registers[reg], slot_strs))
        }
    }
    if strs.length() == 1 {
        return "(no vars)\n"
    }
    return strings::join(strs, "")
}

// SlotCanonicalizer is a table used to lookup and canonicalize
// LocalSlot's in a type insensitive way (e.g. taking into account the
// base name, offset, and width of the slot, but ignoring the slot
// type).
struct SlotCanonicalizer {
    slmap: {SlotKey: SlKeyIdx},
    slkeys: [LocalSlot],
}

//go:linkname new_slot_canonicalizer cmd/compile/internal/ssa.newSlotCanonicalizer
function new_slot_canonicalizer() -> &SlotCanonicalizer {
    return &SlotCanonicalizer { slmap: ({SlotKey: SlKeyIdx})::new(), slkeys: [LocalSlot { n: nil }] }
}

export type SlKeyIdx = uint32

const NO_SLOT = 0 as SlKeyIdx

// SlotKey is a type-insensitive encapsulation of a LocalSlot; it
// is used to key a map within slotCanonicalizer.
struct SlotKey {
    name: &ir::Name,
    offset: int64,
    width: int64,
    split_of: SlKeyIdx,
    split_offset: int64,
}

// SlotCanonicalizer.lookup looks up a LocalSlot in the slot canonicalizer "sc", returning
// a canonical index for the slot, and adding it to the table if need
// be. Return value is the canonical slot index, and a boolean indicating
// whether the slot was found in the table already (TRUE => found).
function (mutable sc: &SlotCanonicalizer).lookup(mutable ls: LocalSlot) -> (SlKeyIdx, boolean) {
    let mutable split = NO_SLOT
    if ls.split_of != nil {
        (split, _) = sc.lookup(*ls.split_of)
    }
    let k = SlotKey { name: ls.n, offset: ls.off, width: ls.type.size(), split_of: split, split_offset: ls.split_offset }
    {
        let (idx, ok) = sc.slmap[k]
        if ok {
            return (idx, true)
        }
    }
    let rv = sc.slkeys.length() as SlKeyIdx
    sc.slkeys = sc.slkeys.appending(ls)
    sc.slmap[k] = rv
    return (rv, false)
}

function (sc: &SlotCanonicalizer).canon_slot(idx: SlKeyIdx) -> LocalSlot {
    return sc.slkeys[idx]
}

//go:linkname populate_abi_in_reg_arg_ops cmd/compile/internal/ssa.PopulateABIInRegArgOps
// populate_abi_in_reg_arg_ops examines the entry block of the function
// and looks for incoming parameters that have missing or partial
// OpArg{Int,Float}Reg values, inserting additional values in
// cases where they are missing. Example:
// func foo(s string, used int, notused int) int {
// return s.length() + used
// }
// In the function above, the incoming parameter "used" is fully live,
// "notused" is not live, and "s" is partially live (only the length
// field of the string is used). At the point where debug value
// analysis runs, we might expect to see an entry block with:
// b1:
// v4 = ArgIntReg <uintptr> {s+8} [0] : BX
// v5 = ArgIntReg <int> {used} [0] : CX
// While this is an accurate picture of the live incoming params,
// we also want to have debug locations for non-live params (or
// their non-live pieces), e.g. something like
// b1:
// v9 = ArgIntReg <*uint8> {s+0} [0] : AX
// v4 = ArgIntReg <uintptr> {s+8} [0] : BX
// v5 = ArgIntReg <int> {used} [0] : CX
// v10 = ArgIntReg <int> {unused} [0] : DI
// This function examines the live OpArg{Int,Float}Reg values and
// synthesizes new (dead) values for the non-live params or the
// non-live pieces of partially live params.
export function populate_abi_in_reg_arg_ops(mutable f: &Func) {
    let mutable pri = f.abi_self.abi_analyze_func_type(f.type)
    let mutable sc = new_slot_canonicalizer()
    for sl in f.names {
        sc.lookup(*sl)
    }
    let add_to_nv = function(v: &Value, sl: LocalSlot) {
        let (mutable values, ok) = f.named_values[sl]
        if not ok {
            let sla = f.local_slot_addr(sl)
            f.names = f.names.appending(sla)
        } else {
            for ev in values {
                if v == ev {
                    return
                }
            }
        }
        values = values.appending(v)
        f.named_values[sl] = values
    }
    let mutable new_values: [&Value] = []
    let abi_reg_index_to_register = function(reg: abi::RegIndex) -> int8 {
        let i = f.abi_self.float_index_for(reg)
        if i >= 0 {
            return f.config.float_param_regs[i]
        } else {
            return f.config.int_param_regs[reg]
        }
    }
    let mutable pos = src::XPos {}
    if f.entry.values.length() != 0 {
        pos = f.entry.values[0].pos
    }
    let synthesize_op_int_float_arg = function(n: &ir::Name, t: &types::Type, reg: abi::RegIndex, sl: LocalSlot) -> &Value {
        let aux = &AuxNameOffset { name: n, offset: sl.off }
        let (op, aux_int) = arg_op_and_register_for(reg, f.abi_self)
        let mutable v = f.new_value_no_block(op, t, pos)
        v.aux_int = aux_int
        v.aux = aux
        v.args = nil
        v.block = f.entry
        new_values = new_values.appending(v)
        add_to_nv(v, sl)
        f.set_home(v, &f.config.registers[abi_reg_index_to_register(reg)])
        return v
    }
    for v in f.entry.values {
        if v.op == OP_ARG_INT_REG or v.op == OP_ARG_FLOAT_REG {
            let aux = assert_as<&AuxNameOffset>(v.aux)
            let sl = LocalSlot { n: aux.name, type: v.type, off: aux.offset }
            let (idx, _) = sc.lookup(sl)
            add_to_nv(v, sc.canon_slot(idx))
        } else if v.op.is_call() {
            break
        }
    }
    for inp in pri.in_params() {
        if not is_named_reg_param(inp) {
            continue
        }
        let n = inp.name
        let (types, offsets) = inp.register_types_and_offsets()
        for (k, t) in types {
            let piece_slot = LocalSlot { n: n, type: t, off: offsets[k] }
            let (_, found) = sc.lookup(piece_slot)
            if not found {
                synthesize_op_int_float_arg(n, t, inp.registers[k], piece_slot)
            }
        }
    }
    f.entry.values = new_values.extend(f.entry.values)
}

//go:linkname build_func_debug cmd/compile/internal/ssa.BuildFuncDebug
// build_func_debug builds debug information for f, placing the results
// in "rval". f must be fully processed, so that each Value is where it
// will be when machine code is emitted.
export function build_func_debug(ctxt: &obj::Link, mutable f: &Func, logging_level: integer, stack_offset: (LocalSlot) -> int32, mutable rval: &FuncDebug) {
    if f.reg_alloc == nil {
        f.fatalf("BuildFuncDebug on func %v that has not been fully processed", f)
    }
    let mutable state = &f.cache.debug_state
    state.logging_level = logging_level % 1000
    state.converge_count = logging_level / 1000
    state.f = f
    state.registers = f.config.registers
    state.stack_offset = stack_offset
    state.ctxt = ctxt
    if buildcfg::experiment.flags.regabi_args {
        populate_abi_in_reg_arg_ops(f)
    }
    if state.logging_level > 0 {
        state.logf("Generating location lists for function %q\n", f.name)
    }
    if state.var_parts == nil {
        state.var_parts = ({&ir::Name: [SlotID]})::new()
    } else {
        state.var_parts.clear()
    }
    state.slots = state.slots[..<0]
    state.vars = state.vars[..<0]
    for (i, slot) in f.names {
        state.slots = state.slots.appending(*slot)
        if ir::is_synthetic(slot.n) or not is_var_wanted_for_debug(slot.n) {
            continue
        }
        let mutable top_slot = slot
        while top_slot.split_of != nil {
            top_slot = top_slot.split_of
        }
        {
            let (_, ok) = state.var_parts[top_slot.n]
            if not ok {
                state.vars = state.vars.appending(top_slot.n)
            }
        }
        state.var_parts[top_slot.n] = state.var_parts[top_slot.n].appending(i as SlotID)
    }
    for b in f.blocks {
        for v in b.values {
            if v.op == OP_VAR_DEF {
                let n = assert_as<&ir::Name>(v.aux)
                if ir::is_synthetic(n) or not is_var_wanted_for_debug(n) {
                    continue
                }
                {
                    let (_, ok) = state.var_parts[n]
                    if not ok {
                        let slot = LocalSlot { n: n, type: v.type, off: 0 }
                        state.slots = state.slots.appending(slot)
                        state.var_parts[n] = [(state.slots.length() - 1) as SlotID]
                        state.vars = state.vars.appending(n)
                    }
                }
            }
        }
    }
    if state.var_slots.capacity() < state.vars.length() {
        state.var_slots = ([[SlotID]])::with_length(state.vars.length())
    } else {
        state.var_slots = state.var_slots[..<state.vars.length()]
        for i in 0..<state.var_slots.length() {
            state.var_slots[i] = state.var_slots[i][..<0]
        }
    }
    if state.slot_vars.capacity() < state.slots.length() {
        state.slot_vars = ([VarID])::with_length(state.slots.length())
    } else {
        state.slot_vars = state.slot_vars[..<state.slots.length()]
    }
    for (var_id, n) in state.vars {
        let parts = state.var_parts[n]
        slices::sort_func(parts, function(a: SlotID, b: SlotID) -> integer {
            return cmp::compare(var_offset(state.slots[a]), var_offset(state.slots[b]))
        })
        state.var_slots[var_id] = parts
        for slot_id in parts {
            state.slot_vars[slot_id] = var_id as VarID
        }
    }
    state.initialize_cache(f, state.var_parts.length(), state.slots.length())
    for (i, slot) in f.names {
        if ir::is_synthetic(slot.n) or not is_var_wanted_for_debug(slot.n) {
            continue
        }
        for value in f.named_values[*slot] {
            state.value_names[value.id] = state.value_names[value.id].appending(i as SlotID)
        }
    }
    let block_locs = state.liveness()
    state.build_location_lists(block_locs)
    rval.slots = state.slots
    rval.var_slots = state.var_slots
    rval.vars = state.vars
    rval.location_lists = state.lists
}

// DebugState.liveness walks the function in control flow order, calculating the start
// and end state of each block.
function (mutable state: &DebugState).liveness() -> [&BlockDebug] {
    let mutable block_locs = ([&BlockDebug])::with_length(state.f.num_blocks())
    let mutable counter_time = 1 as int32
    let po = state.f.postorder()
    let mutable converged = false
    let keep_going = function(k: integer) -> boolean {
        if state.converge_count == 0 {
            return not converged
        }
        return k < state.converge_count
    }
    {
        let mutable k = 0
        while keep_going(k) {
            if state.logging_level > 0 {
                state.logf("Liveness pass %d\n", k)
            }
            converged = true
            {
                let mutable i = po.length() - 1
                while i >= 0 {
                    let b = po[i]
                    let mutable locs = block_locs[b.id]
                    if locs == nil {
                        locs = state.alloc_block(b)
                        block_locs[b.id] = locs
                    }
                    let (mutable start_state, block_changed) = state.merge_predecessors(b, block_locs, nil, false)
                    locs.last_checked_time = counter_time
                    counter_time += 1
                    if state.logging_level > 1 {
                        state.logf("Processing %v, block changed %v, initial state:\n%v", b, block_changed, state.state_string(state.current_state))
                    }
                    if block_changed {
                        converged = false
                        let mutable changed = false
                        state.changed_slots.clear()
                        for v in b.values {
                            let mutable slots = state.value_names[v.id]
                            let mutable source: &Value = nil
                            when v.op is {
                                OP_STORE_REG => {
                                    source = v.args[0]
                                }
                                OP_LOAD_REG => {
                                    {
                                        let a = v.args[0]
                                        when a.op is {
                                            OP_ARG | OP_PHI => {
                                                source = a
                                            }
                                            OP_STORE_REG => {
                                                source = a.args[0]
                                            }
                                            _ => {
                                                if state.logging_level > 1 {
                                                    state.logf("at %v: load with unexpected source op: %v (%v)\n", v, a.op, a)
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                            if source != nil and k == 0 {
                                slots = slots.extend(state.value_names[source.id])
                                state.value_names[v.id] = slots
                            }
                            let (reg, _) = try_as<&Register>(state.f.get_home(v.id))
                            let c = state.process_value(v, slots, reg)
                            changed = changed or c
                        }
                        if state.logging_level > 1 {
                            state.logf("Block %v done, locs:\n%v", b, state.state_string(state.current_state))
                        }
                        locs.relevant = locs.relevant or changed
                        if not changed {
                            locs.end_state = start_state
                        } else {
                            for id in state.changed_slots.contents() {
                                let slot_id = id as SlotID
                                let slot_loc = state.current_state.slots[slot_id]
                                if slot_loc.absent() {
                                    start_state.delete(slot_id as int32)
                                    continue
                                }
                                let old = start_state.find(slot_id as int32)
                                {
                                    let (old_ls, ok) = try_as<&LiveSlot>(old)
                                    if not ok or old_ls.var_loc != slot_loc {
                                        start_state.insert(slot_id as int32, &LiveSlot { var_loc: slot_loc })
                                    }
                                }
                            }
                            locs.end_state = start_state
                        }
                        locs.last_changed_time = counter_time
                    }
                    counter_time += 1
                    i -= 1
                }
            }
            k += 1
        }
    }
    return block_locs
}

// DebugState.merge_predecessors takes the end state of each of b's predecessors and
// intersects them to form the starting state for b. It puts that state
// in blockLocs[b.ID].startState, and fills state.currentState with it.
// It returns the start state and whether this is changed from the
// previously approximated value of startState for this block.  After
// the first call, subsequent calls can only shrink startState.
// Passing forLocationLists=true enables additional side-effects that
// are necessary for building location lists but superfluous while still
// iterating to an answer.
// If previousBlock is non-nil, it registers changes vs. that block's
// end state in state.changedVars. Note that previousBlock will often
// not be a predecessor.
// Note that mergePredecessors behaves slightly differently between
// first and subsequent calls for a block.  For the first call, the
// starting state is approximated by taking the state from the
// predecessor whose state is smallest, and removing any elements not
// in all the other predecessors; this makes the smallest number of
// changes and shares the most state.  On subsequent calls the old
// value of startState is adjusted with new information; this is judged
// to do the least amount of extra work.
// To improve performance, each block's state information is marked with
// lastChanged and lastChecked "times" so unchanged predecessors can be
// skipped on after-the-first iterations.  Doing this allows extra
// iterations by the caller to be almost free.
// It is important to know that the set representation used for
// startState, endState, and merges can share data for two sets where
// one is a small delta from the other.  Doing this does require a
// little care in how sets are updated, both in mergePredecessors, and
// using its result.
function (mutable state: &DebugState).merge_predecessors(mutable b: &Block, mutable block_locs: [&BlockDebug], mutable previous_block: &Block, for_location_lists: boolean) -> (abt::T, boolean) {
    let preds_buf: [&Block; 10] = ([&Block; 10])::zero()
    let mutable preds = preds_buf[..<0]
    let mutable locs = block_locs[b.id]
    let mutable block_changed = not locs.ever_processed
    let updating = locs.ever_processed
    for pred in b.preds {
        {
            let bl = block_locs[pred.b.id]
            if bl != nil and bl.ever_processed {
                preds = preds.appending(pred.b)
            }
        }
    }
    locs.ever_processed = true
    if state.logging_level > 1 {
        let preds2 = ([&Block])::with_length(preds.length())
        preds2.copy_from(preds)
        state.logf("Merging %v into %v (changed=%d, checked=%d)\n", preds2, b, locs.last_changed_time, locs.last_checked_time)
    }
    state.changed_vars.clear()
    let mark_changed_vars = function(mutable slots: abt::T, mutable merged: abt::T) {
        if not for_location_lists {
            return
        }
        {
            let mutable it = slots.iterator()
            while not it.done() {
                let (k, v) = it.next()
                let m = merged.find(k)
                if m == nil or (assert_as<&LiveSlot>(v)).var_loc != (assert_as<&LiveSlot>(m)).var_loc {
                    state.changed_vars.add(state.slot_vars[k] as ID)
                }
            }
        }
    }
    let reset = function(our_start_state: abt::T) {
        if not (for_location_lists or block_changed) {
            return
        }
        state.current_state.reset(our_start_state)
    }
    if preds.length() == 0 {
        if previous_block != nil {
            state.f.fatalf("Function %v, block %s with no predecessors is not first block, has previous %s", state.f, b.string(), previous_block.string())
        }
        reset(abt::T {})
        return (abt::T {}, block_changed)
    }
    let l0 = block_locs[preds[0].id]
    let p0 = l0.end_state
    if preds.length() == 1 {
        if previous_block != nil and preds[0].id != previous_block.id {
            mark_changed_vars(block_locs[previous_block.id].end_state, p0)
        }
        locs.start_state = p0
        block_changed = block_changed or l0.last_changed_time > locs.last_checked_time
        reset(p0)
        return (p0, block_changed)
    }
    if updating {
        {
            let mutable i = preds.length() - 1
            while i >= 0 {
                let pred = preds[i]
                if block_locs[pred.id].last_changed_time > locs.last_checked_time {
                    i -= 1
                    continue
                }
                preds[i] = preds[preds.length() - 1]
                preds = preds[..<preds.length() - 1]
                if state.logging_level > 2 {
                    state.logf("Pruned b%d, lastChanged was %d but b%d lastChecked is %d\n", pred.id, block_locs[pred.id].last_changed_time, b.id, locs.last_checked_time)
                }
                i -= 1
            }
        }
        if preds.length() == 0 {
            block_changed = false
            reset(locs.start_state)
            if state.logging_level > 2 {
                state.logf("Early out, no predecessors changed since last check\n")
            }
            if previous_block != nil {
                mark_changed_vars(block_locs[previous_block.id].end_state, locs.start_state)
            }
            return (locs.start_state, block_changed)
        }
    }
    let mutable base_id = preds[0].id
    let mutable base_state = p0
    for pred in preds[1..] {
        if block_locs[pred.id].end_state.size() < base_state.size() {
            base_state = block_locs[pred.id].end_state
            base_id = pred.id
        }
    }
    if state.logging_level > 2 {
        state.logf("Starting %v with state from b%v:\n%v", b, base_id, state.block_end_state_string(block_locs[base_id]))
        for pred in preds {
            if pred.id == base_id {
                continue
            }
            state.logf("Merging in state from %v:\n%v", pred, state.block_end_state_string(block_locs[pred.id]))
        }
    }
    state.current_state.reset(abt::T {})
    let mutable slot_locs = state.current_state.slots
    let mutable new_state = base_state
    if updating {
        new_state = block_locs[b.id].start_state
    }
    {
        let mutable it = new_state.iterator()
        while not it.done() {
            let (k, d) = it.next()
            let this_slot = assert_as<&LiveSlot>(d)
            let mutable x = this_slot.var_loc
            let x0 = x
            for other in preds {
                if not updating and other.id == base_id {
                    continue
                }
                let other_slot = block_locs[other.id].end_state.find(k)
                if other_slot == nil {
                    x = VarLoc {}
                    break
                }
                let y = (assert_as<&LiveSlot>(other_slot)).var_loc
                x = x.intersect(y)
                if x.absent() {
                    x = VarLoc {}
                    break
                }
            }
            if x.absent() {
                if not x0.absent() {
                    block_changed = true
                    new_state.delete(k)
                }
                slot_locs[k] = VarLoc {}
                continue
            }
            if x != x0 {
                block_changed = true
                new_state.insert(k, &LiveSlot { var_loc: x })
            }
            slot_locs[k] = x
            let mutable mask = x.registers as uint64
            loop {
                if mask == 0 {
                    break
                }
                let reg = bits::trailing_zeros64(mask) as uint8
                mask &= ~(1 << reg)
                state.current_state.registers[reg] = state.current_state.registers[reg].appending(k as SlotID)
            }
        }
    }
    if previous_block != nil {
        mark_changed_vars(block_locs[previous_block.id].end_state, new_state)
    }
    locs.start_state = new_state
    return (new_state, block_changed)
}

// DebugState.process_value updates locs and state.registerContents to reflect v, a
// value with the names in vSlots and homed in vReg.  "v" becomes
// visible after execution of the instructions evaluating it. It
// returns which VarIDs were modified by the Value's execution.
function (mutable state: &DebugState).process_value(v: &Value, v_slots: [SlotID], v_reg: &Register) -> boolean {
    let mutable locs = state.current_state
    let mutable changed = false
    let set_slot = function(slot: SlotID, loc: VarLoc) {
        changed = true
        state.changed_vars.add(state.slot_vars[slot] as ID)
        state.changed_slots.add(slot as ID)
        state.current_state.slots[slot] = loc
    }
    let mutable clobbers = opcode_table[v.op].reg.clobbers
    loop {
        if clobbers.empty() {
            break
        }
        let reg = clobbers.pick_reg()
        clobbers = clobbers.remove_reg(reg)
        for slot in locs.registers[reg] {
            if state.logging_level > 1 {
                state.logf("at %v: %v clobbered out of %v\n", v, state.slots[slot], &state.registers[reg])
            }
            let last = locs.slots[slot]
            if last.absent() {
                state.f.fatalf("at %v: slot %v in register %v with no location entry", v, state.slots[slot], &state.registers[reg])
                continue
            }
            let regs = last.registers & ~(1 << reg)
            set_slot(slot, VarLoc { registers: regs, stack_offset: last.stack_offset })
        }
        locs.registers[reg] = locs.registers[reg][..<0]
    }
    when {
        v.op == OP_VAR_DEF => {
            let n = assert_as<&ir::Name>(v.aux)
            if ir::is_synthetic(n) or not is_var_wanted_for_debug(n) {
                break
            }
            let slot_id = state.var_parts[n][0]
            let mutable stack_offset: StackOffset = 0
            if v.op == OP_VAR_DEF {
                stack_offset = ((state.stack_offset(state.slots[slot_id]) << 1) | 1) as StackOffset
            }
            set_slot(slot_id, VarLoc { registers: 0, stack_offset: stack_offset })
            if state.logging_level > 1 {
                if v.op == OP_VAR_DEF {
                    state.logf("at %v: stack-only var %v now live\n", v, state.slots[slot_id])
                } else {
                    state.logf("at %v: stack-only var %v now dead\n", v, state.slots[slot_id])
                }
            }
        }
        v.op == OP_ARG => {
            let home = assert_as<LocalSlot>(state.f.get_home(v.id))
            let stack_offset = (state.stack_offset(home) << 1) | 1
            for slot in v_slots {
                if state.logging_level > 1 {
                    state.logf("at %v: arg %v now on stack in location %v\n", v, state.slots[slot], home)
                    {
                        let last = locs.slots[slot]
                        if not last.absent() {
                            state.logf("at %v: unexpected arg op on already-live slot %v\n", v, state.slots[slot])
                        }
                    }
                }
                set_slot(slot, VarLoc { registers: 0, stack_offset: stack_offset as StackOffset })
            }
        }
        v.op == OP_STORE_REG => {
            let home = assert_as<LocalSlot>(state.f.get_home(v.id))
            let stack_offset = (state.stack_offset(home) << 1) | 1
            for slot in v_slots {
                let last = locs.slots[slot]
                if last.absent() {
                    if state.logging_level > 1 {
                        state.logf("at %v: unexpected spill of unnamed register %s\n", v, v_reg)
                    }
                    break
                }
                set_slot(slot, VarLoc { registers: last.registers, stack_offset: stack_offset as StackOffset })
                if state.logging_level > 1 {
                    state.logf("at %v: %v spilled to stack location %v@%d\n", v, state.slots[slot], home, state.stack_offset(home))
                }
            }
        }
        v_reg != nil => {
            if state.logging_level > 1 {
                let mutable new_slots = ([boolean])::with_length(state.slots.length())
                for slot in v_slots {
                    new_slots[slot] = true
                }
                for slot in locs.registers[v_reg.num] {
                    if not new_slots[slot] {
                        state.logf("at %v: overwrote %v in register %v\n", v, state.slots[slot], v_reg)
                    }
                }
            }
            for slot in locs.registers[v_reg.num] {
                let last = locs.slots[slot]
                set_slot(slot, VarLoc { registers: last.registers & ~(1 << (v_reg.num as uint8)), stack_offset: last.stack_offset })
            }
            locs.registers[v_reg.num] = locs.registers[v_reg.num][..<0]
            locs.registers[v_reg.num] = locs.registers[v_reg.num].extend(v_slots)
            for slot in v_slots {
                if state.logging_level > 1 {
                    state.logf("at %v: %v now in %s\n", v, state.slots[slot], v_reg)
                }
                let last = locs.slots[slot]
                set_slot(slot, VarLoc { registers: (1 << (v_reg.num as uint8)) | last.registers, stack_offset: last.stack_offset })
            }
        }
    }
    return changed
}

//go:linkname var_offset cmd/compile/internal/ssa.varOffset
// var_offset returns the offset of slot within the user variable it was
// decomposed from. This has nothing to do with its stack offset.
function var_offset(mutable slot: LocalSlot) -> int64 {
    let mutable offset = slot.off
    let mutable s = &slot
    while s.split_of != nil {
        offset += s.split_offset
        s = s.split_of
    }
    return offset
}

// A pendingEntry represents the beginning of a location list entry, missing
// only its end coordinate.
struct PendingEntry {
    present: boolean,
    start_block: ID,
    start_value: ID,
    pieces: [VarLoc],
}

function (mutable e: &PendingEntry).clear() {
    e.present = false
    e.start_block = 0
    e.start_value = 0
    e.pieces.clear()
}

//go:linkname can_merge cmd/compile/internal/ssa.canMerge
// can_merge reports whether a new location description is a superset
// of the (non-empty) pending location description, if so, the two
// can be merged (i.e., pending is still a valid and useful location
// description).
function can_merge(pending: VarLoc, new: VarLoc) -> boolean {
    if pending.absent() and new.absent() {
        return true
    }
    if pending.absent() or new.absent() {
        return false
    }
    if pending.stack_offset.on_stack() and pending.stack_offset != new.stack_offset {
        return false
    }
    if pending.registers & new.registers != pending.registers {
        return false
    }
    return true
}

//go:linkname first_reg cmd/compile/internal/ssa.firstReg
// first_reg returns the first register in set that is present.
function first_reg(set: RegisterSet) -> uint8 {
    if set == 0 {
        return 0
    }
    return bits::trailing_zeros64(set as uint64) as uint8
}

// DebugState.build_location_lists builds location lists for all the user variables
// in state.f, using the information about block state in blockLocs.
// The returned location lists are not fully complete. They are in
// terms of SSA values rather than PCs, and have no base address/end
// entries. They will be finished by PutLocationList.
function (mutable state: &DebugState).build_location_lists(block_locs: [&BlockDebug]) {
    let mutable prev_block: &Block = nil
    for b in state.f.blocks {
        state.merge_predecessors(b, block_locs, prev_block, true)
        for var_id in state.changed_vars.contents() {
            state.update_var(var_id as VarID, b, block_start)
        }
        state.changed_vars.clear()
        if not block_locs[b.id].relevant {
            continue
        }
        let must_be_first = function(v: &Value) -> boolean {
            return v.op == OP_PHI or v.op.is_lowered_get_closure_ptr() or v.op == OP_ARG_INT_REG or v.op == OP_ARG_FLOAT_REG
        }
        let block_prolog_complete = function(v: &Value) -> boolean {
            if b.id != state.f.entry.id {
                return not opcode_table[v.op].zero_width
            } else {
                return v.op == OP_INIT_MEM
            }
        }
        {
            let mutable idx = 0
            while idx < b.values.length() {
                let v = b.values[idx]
                if block_prolog_complete(v) {
                    break
                }
                if not must_be_first(v) and v.op != OP_ARG {
                    idx += 1
                    continue
                }
                let slots = state.value_names[v.id]
                let (reg, _) = try_as<&Register>(state.f.get_home(v.id))
                let changed = state.process_value(v, slots, reg)
                if changed {
                    for var_id in state.changed_vars.contents() {
                        state.update_var(var_id as VarID, v.block, block_start)
                    }
                    state.changed_vars.clear()
                }
                idx += 1
            }
        }
        let mutable zero_width_pending = false
        let mutable prolog_complete = false
        for v in b.values {
            if block_prolog_complete(v) {
                prolog_complete = true
            }
            let slots = state.value_names[v.id]
            let (reg, _) = try_as<&Register>(state.f.get_home(v.id))
            let changed = state.process_value(v, slots, reg)
            if opcode_table[v.op].zero_width {
                if prolog_complete and must_be_first(v) {
                    panic(fmt::errorf("Unexpected placement of op '%s' appearing after non-pseudo-op at beginning of block %s in %s\n%s", v.long_string(), b, b.func.name, b.func))
                }
                if changed {
                    if must_be_first(v) or v.op == OP_ARG {
                        continue
                    }
                    zero_width_pending = true
                }
                continue
            }
            if not changed and not zero_width_pending {
                continue
            }
            zero_width_pending = false
            for var_id in state.changed_vars.contents() {
                state.update_var(var_id as VarID, v.block, v)
            }
            state.changed_vars.clear()
        }
        for var_id in state.changed_vars.contents() {
            state.update_var(var_id as VarID, b, block_end)
        }
        prev_block = b
    }
    if state.logging_level > 0 {
        state.logf("location lists:\n")
    }
    for var_id in 0..<state.lists.length() {
        state.write_pending_entry(var_id as VarID, -1, func_end.id)
        let list = state.lists[var_id]
        if state.logging_level > 0 {
            if list.length() == 0 {
                state.logf("\t%v : empty list\n", state.vars[var_id])
            } else {
                state.logf("\t%v : %d entries\n", state.vars[var_id], list.length())
            }
        }
    }
}

// DebugState.update_var updates the pending location list entry for varID to
// reflect the new locations in curLoc, beginning at v in block b.
// v may be one of the special values indicating block start or end.
function (mutable state: &DebugState).update_var(var_id: VarID, b: &Block, v: &Value) {
    let cur_loc = state.current_state.slots
    let mutable empty = true
    for slot_id in state.var_slots[var_id] {
        if not cur_loc[slot_id].absent() {
            empty = false
            break
        }
    }
    let mutable pending = &state.pending_entries[var_id]
    if empty {
        state.write_pending_entry(var_id, b.id, v.id)
        pending.clear()
        return
    }
    if pending.present {
        let mutable merge = true
        for (i, slot_id) in state.var_slots[var_id] {
            if not can_merge(pending.pieces[i], cur_loc[slot_id]) {
                merge = false
                break
            }
        }
        if merge {
            return
        }
    }
    state.write_pending_entry(var_id, b.id, v.id)
    pending.present = true
    pending.start_block = b.id
    pending.start_value = v.id
    for (i, slot) in state.var_slots[var_id] {
        pending.pieces[i] = cur_loc[slot]
    }
}

// DebugState.write_pending_entry writes out the pending entry for varID, if any,
// terminated at endBlock/Value.
function (mutable state: &DebugState).write_pending_entry(var_id: VarID, end_block: ID, end_value: ID) {
    let pending = state.pending_entries[var_id]
    if not pending.present {
        return
    }
    if pending.start_block == end_block and pending.start_value == end_value {
        if state.logging_level > 1 {
            state.logf("Skipping empty location list for %v in %s\n", state.vars[var_id], state.f.name)
        }
        return
    }
    if state.logging_level > 1 {
        let mutable part_strs: [string] = nil
        for (i, slot) in state.var_slots[var_id] {
            part_strs = part_strs.appending(fmt::sprintf("%v@%v", state.slots[slot], state.loc_string(pending.pieces[i])))
        }
        state.logf("Add entry for %v: \tb%vv%v-b%vv%v = \t%v\n", state.vars[var_id], pending.start_block, pending.start_value, end_block, end_value, strings::join(part_strs, " "))
    }
    let mutable expr: [byte] = nil
    for (i, slot_id) in state.var_slots[var_id] {
        let loc = pending.pieces[i]
        let mutable slot = state.slots[slot_id]
        if not loc.absent() {
            if loc.stack_offset.on_stack() {
                if loc.stack_offset.stack_offset_value() == 0 {
                    expr = expr.appending(dwarf::DW_OP_CALL_FRAME_CFA)
                } else {
                    expr = expr.appending(dwarf::DW_OP_FBREG)
                    expr = dwarf::append_sleb128(expr, loc.stack_offset.stack_offset_value() as int64)
                }
            } else {
                let regnum = state.ctxt.arch.dwarf_registers[state.registers[first_reg(loc.registers)].obj_num()]
                if regnum < 32 {
                    expr = expr.appending(dwarf::DW_OP_REG0 + (regnum as byte))
                } else {
                    expr = expr.appending(dwarf::DW_OP_REGX)
                    expr = dwarf::append_uleb128(expr, regnum as uint64)
                }
            }
        }
        if state.var_slots[var_id].length() > 1 {
            expr = expr.appending(dwarf::DW_OP_PIECE)
            expr = dwarf::append_uleb128(expr, slot.type.size() as uint64)
        }
    }
    let entry = LocListEntry {
        start_block: pending.start_block,
        start_value: pending.start_value,
        end_block: end_block,
        end_value: end_value,
        expr: expr,
    }
    state.lists[var_id] = state.lists[var_id].appending(entry)
}

// FuncDebug.put_location_list adds entries (a location list in structured form)
// to listSym, encoding it in the appropriate DWARF format.
export function (mutable debug_info: &FuncDebug).put_location_list(entries: [LocListEntry], ctxt: &obj::Link, list_sym: &obj::LSym, start_pc: &obj::LSym) {
    if buildcfg::experiment.flags.dwarf5 {
        debug_info.put_location_list_dwarf5(entries, ctxt, list_sym, start_pc)
    } else {
        debug_info.put_location_list_dwarf4(entries, ctxt, list_sym, start_pc)
    }
}

// FuncDebug.put_location_list_dwarf5 adds entries (a location list in structured form)
// to listSym in DWARF 5 format.
export function (debug_info: &FuncDebug).put_location_list_dwarf5(entries: [LocListEntry], ctxt: &obj::Link, mutable list_sym: &obj::LSym, start_pc: &obj::LSym) {
    let get_pc = debug_info.get_pc
    list_sym.write_int(ctxt, list_sym.size, 1, dwarf::DW_LLE_BASE_ADDRESSX)
    list_sym.write_dw_txt_addrx(ctxt, list_sym.size, start_pc, ctxt.dw_text_count * 2)
    let stbuf: [byte; 10] = ([byte; 10])::zero()
    let enbuf: [byte; 10] = ([byte; 10])::zero()
    for entry in entries {
        let begin = get_pc(entry.start_block, entry.start_value)
        let end = get_pc(entry.end_block, entry.end_value)
        list_sym.write_int(ctxt, list_sym.size, 1, dwarf::DW_LLE_OFFSET_PAIR)
        let mutable stb = stbuf[..<0]
        let mutable enb = enbuf[..<0]
        stb = dwarf::append_uleb128(stb, begin as uint64)
        enb = dwarf::append_uleb128(enb, end as uint64)
        list_sym.write_bytes(ctxt, list_sym.size, stb)
        list_sym.write_bytes(ctxt, list_sym.size, enb)
        stb = stbuf[..<0]
        stb = dwarf::append_uleb128(stb, entry.expr.length() as uint64)
        list_sym.write_bytes(ctxt, list_sym.size, stb)
        list_sym.write_bytes(ctxt, list_sym.size, entry.expr)
    }
    list_sym.write_int(ctxt, list_sym.size, 1, dwarf::DW_LLE_END_OF_LIST)
}

// FuncDebug.put_location_list_dwarf4 adds entries (a location list in structured form)
// to listSym in DWARF 4 format.
export function (debug_info: &FuncDebug).put_location_list_dwarf4(entries: [LocListEntry], ctxt: &obj::Link, mutable list_sym: &obj::LSym, start_pc: &obj::LSym) {
    let get_pc = debug_info.get_pc
    if ctxt.use_bas_entries {
        list_sym.write_int(ctxt, list_sym.size, ctxt.arch.arch.ptr_size, ~0)
        list_sym.write_addr(ctxt, list_sym.size, ctxt.arch.arch.ptr_size, start_pc, 0)
    }
    for entry in entries {
        let begin = get_pc(entry.start_block, entry.start_value)
        let mutable end = get_pc(entry.end_block, entry.end_value)
        if begin == 0 and end == 0 {
            end = 1
        }
        if ctxt.use_bas_entries {
            list_sym.write_int(ctxt, list_sym.size, ctxt.arch.arch.ptr_size, begin)
            list_sym.write_int(ctxt, list_sym.size, ctxt.arch.arch.ptr_size, end)
        } else {
            list_sym.write_cu_relative_addr(ctxt, list_sym.size, start_pc, begin)
            list_sym.write_cu_relative_addr(ctxt, list_sym.size, start_pc, end)
        }
        list_sym.write_int(ctxt, list_sym.size, 2, entry.expr.length() as int64)
        list_sym.write_bytes(ctxt, list_sym.size, entry.expr)
    }
    list_sym.write_int(ctxt, list_sym.size, ctxt.arch.arch.ptr_size, 0)
    list_sym.write_int(ctxt, list_sym.size, ctxt.arch.arch.ptr_size, 0)
}

//go:linkname locate_prolog_end cmd/compile/internal/ssa.locatePrologEnd
// locate_prolog_end walks the entry block of a function with incoming
// register arguments and locates the last instruction in the prolog
// that spills a register arg. It returns the ID of that instruction,
// and (where appropriate) the prolog's lowered closure ptr store inst.
// Example:
// b1:
// v3 = ArgIntReg <int> {p1+0} [0] : AX
// ... more arg regs ..
// v4 = ArgFloatReg <float32> {f1+0} [0] : X0
// v52 = MOVQstore <mem> {p1} v2 v3 v1
// ... more stores ...
// v68 = MOVSSstore <mem> {f4} v2 v67 v66
// v38 = MOVQstoreconst <mem> {blob} [val=0,off=0] v2 v32
// Important: locatePrologEnd is expected to work properly only with
// optimization turned off (e.g. "-N"). If optimization is enabled
// we can't be assured of finding all input arguments spilled in the
// entry block prolog.
function locate_prolog_end(f: &Func, need_clo_ctx: boolean) -> (ID, &Value) {
    let is_reg_move_like = function(mutable v: &Value) -> (boolean, ID) {
        let (n, ok) = try_as<&ir::Name>(v.aux)
        let mutable r: ID = 0
        if (not ok or n.class != ir::PPARAM) and not need_clo_ctx {
            return (false, r)
        }
        let mutable reg_inputs = 0
        let mutable mem_inputs = 0
        let mutable sp_inputs = 0
        for a in v.args {
            if a.op == OP_ARG_INT_REG or a.op == OP_ARG_FLOAT_REG or (need_clo_ctx and a.op.is_lowered_get_closure_ptr()) {
                reg_inputs += 1
                r = a.id
            } else if a.type.is_memory() {
                mem_inputs += 1
            } else if a.op == OP_SP {
                sp_inputs += 1
            } else {
                return (false, r)
            }
        }
        return (v.type.is_memory() and mem_inputs == 1 and reg_inputs == 1 and sp_inputs == 1, r)
    }
    let mutable reg_args = ([ID])::with_capacity(32)
    let remove_reg = function(r: ID) -> boolean {
        {
            let mutable i = 0
            while i < reg_args.length() {
                if reg_args[i] == r {
                    reg_args = slices::delete(reg_args, i, i + 1)
                    return true
                }
                i += 1
            }
        }
        return false
    }
    let mutable clo_reg_store: &Value = nil
    for (k, v) in f.entry.values {
        if v.op == OP_ARG_INT_REG or v.op == OP_ARG_FLOAT_REG {
            reg_args = reg_args.appending(v.id)
            continue
        }
        if need_clo_ctx and v.op.is_lowered_get_closure_ptr() {
            reg_args = reg_args.appending(v.id)
            clo_reg_store = v
            continue
        }
        {
            let (ok, r) = is_reg_move_like(v)
            if ok {
                {
                    let removed = remove_reg(r)
                    if removed {
                        if reg_args.length() == 0 {
                            if k < f.entry.values.length() - 1 {
                                return (f.entry.values[k + 1].id, clo_reg_store)
                            }
                            return (block_end.id, clo_reg_store)
                        }
                    }
                }
            }
        }
        if v.op.is_call() {
            return (v.id, clo_reg_store)
        }
    }
    return ((-1) as ID, clo_reg_store)
}

//go:linkname is_named_reg_param cmd/compile/internal/ssa.isNamedRegParam
// is_named_reg_param returns true if the param corresponding to "p"
// is a named, non-blank input parameter assigned to one or more
// registers.
function is_named_reg_param(p: abi::ABIParamAssignment) -> boolean {
    if p.name == nil {
        return false
    }
    let mutable n = p.name
    if n.sym() == nil or n.sym().is_blank() {
        return false
    }
    if p.registers.length() == 0 {
        return false
    }
    return true
}

//go:linkname build_func_debug_no_optimized cmd/compile/internal/ssa.BuildFuncDebugNoOptimized
// build_func_debug_no_optimized populates a FuncDebug object "rval" with
// entries corresponding to the register-resident input parameters for
// the function "f"; it is used when we are compiling without
// optimization but the register ABI is enabled. For each reg param,
// it constructs a 2-element location list: the first element holds
// the input register, and the second element holds the stack location
// of the param (the assumption being that when optimization is off,
// each input param reg will be spilled in the prolog). In addition
// to the register params, here we also build location lists (where
// appropriate for the ".closureptr" compiler-synthesized variable
// needed by the debugger for range func bodies.
export function build_func_debug_no_optimized(ctxt: &obj::Link, mutable f: &Func, logging_enabled: boolean, stack_offset: (LocalSlot) -> int32, mutable rval: &FuncDebug) {
    let need_clo_ctx = f.clo_slot != nil
    let mutable pri = f.abi_self.abi_analyze_func_type(f.type)
    let mutable num_reg_params = 0
    for inp in pri.in_params() {
        if is_named_reg_param(inp) {
            num_reg_params += 1
        }
    }
    if num_reg_params == 0 and not need_clo_ctx {
        return
    }
    let mutable state = DebugState { f: f }
    if logging_enabled {
        state.logf("generating -N reg param loc lists for func %q\n", f.name)
    }
    let mutable clo_reg: int16 = 0
    let mutable extra_for_clo_ctx = 0
    if need_clo_ctx {
        extra_for_clo_ctx = 1
    }
    rval.location_lists = ([[LocListEntry]])::with_length(num_reg_params + extra_for_clo_ctx)
    let (after_prolog_val, clo_reg_store) = locate_prolog_end(f, need_clo_ctx)
    if need_clo_ctx {
        let (mutable reg, _) = try_as<&Register>(state.f.get_home(clo_reg_store.id))
        clo_reg = reg.obj_num()
        if logging_enabled {
            state.logf("needCloCtx is true for func %q, cloreg=%v\n", f.name, reg)
        }
    }
    let add_var_slot = function(name: &ir::Name, typ: &types::Type) {
        let sl = LocalSlot { n: name, type: typ, off: 0 }
        rval.vars = rval.vars.appending(name)
        rval.slots = rval.slots.appending(sl)
        let slid = rval.var_slots.length()
        rval.var_slots = rval.var_slots.appending([slid as SlotID])
    }
    let mutable params: [abi::ABIParamAssignment] = []
    for inp in pri.in_params() {
        if not is_named_reg_param(inp) {
            continue
        }
        if not is_var_wanted_for_debug(inp.name) {
            continue
        }
        add_var_slot(inp.name, inp.type)
        params = params.appending(inp)
    }
    if need_clo_ctx {
        add_var_slot(f.clo_slot, f.clo_slot.type())
        let clo_assign = abi::ABIParamAssignment { type: f.clo_slot.type(), name: f.clo_slot, registers: [0] }
        params = params.appending(clo_assign)
    }
    let mutable pidx = 0
    for inp in params {
        if not is_named_reg_param(inp) {
            continue
        }
        if not is_var_wanted_for_debug(inp.name) {
            continue
        }
        let sl = rval.slots[pidx]
        let n = rval.vars[pidx]
        if after_prolog_val == (-1) as ID {
            if logging_enabled {
                state.logf("locatePrologEnd failed, skipping %v\n", n)
            }
            pidx += 1
            continue
        }
        if logging_enabled {
            state.logf("param %v:\n  [<entry>, %d]:\n", n, after_prolog_val)
        }
        let mutable reg_expr: [byte] = nil
        let (mutable rtypes, _) = inp.register_types_and_offsets()
        let mutable padding = ([uint64])::with_capacity(32)
        padding = inp.compute_padding(padding)
        for (k, r) in inp.registers {
            let mutable reg: int16 = 0
            if n == f.clo_slot {
                reg = clo_reg
            } else {
                reg = obj_reg_for_abi_reg(r, f.config)
            }
            let dwreg = ctxt.arch.dwarf_registers[reg]
            if dwreg < 32 {
                reg_expr = reg_expr.appending(dwarf::DW_OP_REG0 + (dwreg as byte))
            } else {
                reg_expr = reg_expr.appending(dwarf::DW_OP_REGX)
                reg_expr = dwarf::append_uleb128(reg_expr, dwreg as uint64)
            }
            if logging_enabled {
                state.logf("    piece %d -> dwreg %d", k, dwreg)
            }
            if inp.registers.length() > 1 {
                reg_expr = reg_expr.appending(dwarf::DW_OP_PIECE)
                let ts = rtypes[k].size()
                reg_expr = dwarf::append_uleb128(reg_expr, ts as uint64)
                if padding[k] > 0 {
                    if logging_enabled {
                        state.logf(" [pad %d bytes]", padding[k])
                    }
                    reg_expr = reg_expr.appending(dwarf::DW_OP_PIECE)
                    reg_expr = dwarf::append_uleb128(reg_expr, padding[k])
                }
            }
            if logging_enabled {
                state.logf("\n")
            }
        }
        rval.location_lists[pidx] = rval.location_lists[pidx].appending(LocListEntry {
            start_block: f.entry.id,
            start_value: block_start.id,
            end_block: f.entry.id,
            end_value: after_prolog_val,
            expr: reg_expr,
        })
        let mutable stack_expr: [byte] = nil
        let soff = stack_offset(sl)
        if soff == 0 {
            stack_expr = stack_expr.appending(dwarf::DW_OP_CALL_FRAME_CFA)
        } else {
            stack_expr = stack_expr.appending(dwarf::DW_OP_FBREG)
            stack_expr = dwarf::append_sleb128(stack_expr, soff as int64)
        }
        if logging_enabled {
            state.logf("  [%d, <end>): stackOffset=%d\n", after_prolog_val, soff)
        }
        rval.location_lists[pidx] = rval.location_lists[pidx].appending(LocListEntry {
            start_block: f.entry.id,
            start_value: after_prolog_val,
            end_block: f.entry.id,
            end_value: func_end.id,
            expr: stack_expr,
        })
        pidx += 1
    }
}

//go:linkname is_var_wanted_for_debug cmd/compile/internal/ssa.IsVarWantedForDebug
// is_var_wanted_for_debug returns true if the debug info for the node should
// be generated.
// For example, internal variables for range-over-func loops have little
// value to users, so we don't generate debug info for them.
export function is_var_wanted_for_debug(n: ir::Node) -> boolean {
    let mutable name = n.sym().name
    if name.length() > 0 and name[0] == '&' {
        name = name[1..]
    }
    if name.length() > 0 and name[0] == '#' {
        return strings::has_prefix(name, "#yield")
    }
    return true
}
