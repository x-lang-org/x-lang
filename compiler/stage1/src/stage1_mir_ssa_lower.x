// X stage1 self-hosting compiler: out-of-SSA lowering back to slot-style MIR
// (module stage1_mir_ssa_lower)
//
// Pipeline position: HIR -> MIR -> [SSA over MIR] -> MIR -> LIR -> XIR.
// This module lowers a verified `Stage1MirSsaProgram` (from
// `stage1_mir_ssa.from_mir`, optionally after
// `stage1_mir_ssa_opt.optimize_program`) back to a slot-style
// `Stage1MirProgram` that passes `stage1_mir.verify_program`.  The release
// path of `stage1_pipeline` runs:
//   MIR -> from_mir -> optimize_program -> to_mir_with_template -> verify -> LIR
// for scalar programs in the SSA subset; programs outside that subset (or an
// SSA-layer error) fall back to the legacy `stage1_mir_opt` optimizer.
//
// Public API (module-qualified calls use the `stage1_mir_ssa_lower.` prefix):
//   stage1_mir_ssa_lower_to_mir(ssa)
//       -> Result<Stage1MirProgram, Stage1MirSsaError>
//   stage1_mir_ssa_lower_to_mir_with_template(ssa, template)
//       -> Result<Stage1MirProgram, Stage1MirSsaError>
//   stage1_mir_ssa_lower_error_text(err) -> string (alias of
//       stage1_mir_ssa.error_text for callers that only import this module)
//
// Lowering algorithm:
//   1. Verify the input SSA program (`stage1_mir_ssa.verify_program`).  The
//      SSA verifier guarantees a single entry block (index 0), no unreachable
//      blocks, exact phi predecessor lists, single definitions and dominance.
//      Unreachable MIR blocks are dropped during SSA construction and never
//      appear here; a hand-built SSA program with an unreachable block is
//      rejected by the SSA verifier with its typed `ssa_unreachable_block`
//      error.
//   2. Slot assignment (deterministic): every SSA value gets a physical MIR
//      slot.  The preferred slot is `sv_slot` (the originating MIR slot id),
//      so straight-line code keeps its original slot numbering and a template
//      MIR program keeps its complete value table (ids, kinds, order).  To
//      avoid clobbering live values when an optimization extended a live
//      range (for example copy propagation across a redefinition), SSA-value
//      liveness is computed over the CFG (phi incoming values are live on
//      their predecessor edge, phi destinations are defined at block entry)
//      and an interference graph is built from: definitions vs. values live
//      after them, block-entry live sets, phi destinations vs. live-in
//      values, and mutual phi destinations.  A value uses its preferred slot
//      only when the slot kind matches and no already-assigned interfering
//      value occupies it; otherwise a fresh slot is appended to the value
//      table.  Parameters are assigned first and always get distinct slots.
//   3. Phi elimination: for each CFG edge P -> S where S has phis, the
//      incoming values are copied into the phi destinations using
//      parallel-copy semantics.  Every edge with at least one non-trivial
//      copy gets a dedicated edge block (fresh label, appended after the SSA
//      blocks) that performs the copies and jumps to S; P's terminator edge
//      is redirected to that edge block.  Dedicated edge blocks are required
//      for blocks with multiple successors (conditional target/fallthrough)
//      so copies only run on the taken edge and never clobber the condition
//      or values needed by the other edge.  The parallel copy is
//      sequentialized deterministically: first emit any copy whose
//      destination is not a source of a remaining copy; when only cycles
//      remain (phi swap cycles), allocate a fresh temporary slot, emit
//      `temp = old_dst`, rewrite remaining sources equal to `old_dst` to
//      `temp`, and continue.  Self-copies (destination slot equals source
//      slot) are omitted because the slot already holds the incoming value.
//   4. Instructions and terminators are converted back to `mi_*` with operands
//      and destinations mapped through the slot assignment; `si_convert`
//      becomes `mi_convert` (both int->float and float->int), float constants
//      keep exact 64-bit `bits`, branch target/fallthrough labels are
//      redirected through edge blocks, return/trap messages are preserved.
//   5. The output MIR program is verified with `stage1_mir.verify_program`
//      before being returned; a failure is reported as
//      `ssa_lower_failed` (an internal invariant bug, never expected for
//      verified SSA input).
//
// Template mode:
//   `to_mir_with_template(ssa, template)` uses each same-named function's
//   value table (ids/kinds/order) from `template` as the initial slot table.
//   This preserves the original XIR/MIR slot numbering and unused slots (for
//   example dead slots that SSA compaction removed) so release pipeline
//   output stays compatible with existing slot-kind metadata and golden
//   tests.  Any fresh slots required by interference or parallel-copy
//   temporaries are appended after the template table.  The template must be
//   a verified MIR program; a function missing from the template simply uses
//   the standalone slot-table rules.
//
// Honest limits (prototype scope):
//   - Scalar subset only (int, bool, char, float-bits values; scalar or unit
//     returns), matching stage1_mir_ssa.  Unit/unknown value kinds are
//     rejected by SSA construction and handled by the pipeline fallback.
//   - Float values are lowered structurally with exact bit patterns and
//     int<->float conversions; this module does not evaluate or fold floats.
//   - The synthetic SSA preheader block is kept as the MIR entry block (with
//     the original entry reached through its normal edge), so the entry block
//     label may be the synthetic preheader label rather than 0.  All labels
//     are preserved from SSA except newly created edge blocks.
//   - No register coalescing beyond preferred-slot reuse; interference
//     conflicts receive fresh slots.  Block ordering is deterministic: SSA
//     blocks in their original order followed by edge blocks in predecessor
//     order, then successor target/fallthrough order.

module stage1_mir_ssa_lower

import stage1_mir
import stage1_mir_ssa

// ---------------------------------------------------------------- internal types

record Stage1MirSsaLowerLiveness {
    ll_live_in: [[boolean]],
    ll_live_out: [[boolean]],
}

record Stage1MirSsaLowerAlloc {
    la_kinds: [Stage1MirKind],
    la_claimed: [boolean],
    la_next: integer,
    la_value_slot: [integer],
}

record Stage1MirSsaLowerCopy {
    lc_dst: integer,
    lc_src: integer,
    lc_kind: Stage1MirKind,
}

record Stage1MirSsaLowerEdge {
    le_from: integer,
    le_to: integer,
}

// ---------------------------------------------------------------- helpers

function stage1_mir_ssa_lower_error_text(err: Stage1MirSsaError) -> string {
    return stage1_mir_ssa.error_text(err)
}

function stage1_mir_ssa_lower_fail(fname: string, message: string) {
    throw Stage1MirSsaError.ssa_lower_failed(func: fname, message: message)
}

function stage1_mir_ssa_lower_kind_equal(a: Stage1MirKind, b: Stage1MirKind) -> boolean {
    return stage1_mir.kind_code(a) == stage1_mir.kind_code(b)
}

function stage1_mir_ssa_lower_int_list(count: integer, initial: integer) -> [integer] {
    let mutable out: [integer] = []
    let mutable i = 0
    while i < count {
        out.push(initial)
        i += 1
    }
    return out
}

function stage1_mir_ssa_lower_bool_list(count: integer, initial: boolean) -> [boolean] {
    let mutable out: [boolean] = []
    let mutable i = 0
    while i < count {
        out.push(initial)
        i += 1
    }
    return out
}

function stage1_mir_ssa_lower_copy_bools(items: [boolean]) -> [boolean] {
    let mutable out: [boolean] = []
    let mutable i = 0
    while i < items.length() {
        out.push(items[i])
        i += 1
    }
    return out
}

function stage1_mir_ssa_lower_list_contains(items: [integer], value: integer) -> boolean {
    let mutable i = 0
    while i < items.length() {
        if items[i] == value then {
            return true
        }
        i += 1
    }
    return false
}

function stage1_mir_ssa_lower_find_label_index(labels: [integer], label: integer) -> integer {
    let mutable i = 0
    while i < labels.length() {
        if labels[i] == label then {
            return i
        }
        i += 1
    }
    return -1
}

function stage1_mir_ssa_lower_find_block_index(func: Stage1MirFunc, label: integer) -> integer {
    let mutable i = 0
    while i < func.mf_blocks.length() {
        if func.mf_blocks[i].mb_label == label then {
            return i
        }
        i += 1
    }
    return -1
}

function stage1_mir_ssa_lower_kinds_of(values: [Stage1MirSsaValue], nvals: integer, fname: string) -> [Stage1MirKind] {
    let mutable kinds: [Stage1MirKind] = []
    let mutable seen: [boolean] = []
    let mutable i = 0
    while i < nvals {
        kinds.push(Stage1MirKind.mk_unknown)
        seen.push(false)
        i += 1
    }
    i = 0
    while i < values.length() {
        let v = values[i]
        if v.sv_id < 0 or v.sv_id >= nvals then {
            stage1_mir_ssa_lower_fail(fname, "internal: SSA value id " + string(v.sv_id) + " is out of range")
        }
        if seen[v.sv_id] then {
            stage1_mir_ssa_lower_fail(fname, "internal: duplicate SSA value id " + string(v.sv_id))
        }
        if not stage1_mir.kind_is_value(v.sv_kind) then {
            stage1_mir_ssa_lower_fail(fname, "internal: SSA value v" + string(v.sv_id) + " has non-scalar kind " + stage1_mir.kind_text(v.sv_kind))
        }
        seen[v.sv_id] = true
        kinds[v.sv_id] = v.sv_kind
        i += 1
    }
    i = 0
    while i < nvals {
        if not seen[i] then {
            stage1_mir_ssa_lower_fail(fname, "internal: SSA value v" + string(i) + " is missing from the value table")
        }
        i += 1
    }
    return kinds
}

function stage1_mir_ssa_lower_values_by_id(values: [Stage1MirSsaValue], nvals: integer, fname: string) -> [Stage1MirSsaValue] {
    let mutable out: [Stage1MirSsaValue] = []
    let mutable i = 0
    while i < nvals {
        out.push(Stage1MirSsaValue(sv_id: i, sv_kind: Stage1MirKind.mk_unknown, sv_slot: -1))
        i += 1
    }
    i = 0
    while i < values.length() {
        let v = values[i]
        if v.sv_id < 0 or v.sv_id >= nvals then {
            stage1_mir_ssa_lower_fail(fname, "internal: SSA value id " + string(v.sv_id) + " is out of range")
        }
        out[v.sv_id] = v
        i += 1
    }
    return out
}

function stage1_mir_ssa_lower_slot_of(slots: [integer], value: integer, fname: string) -> integer {
    if value < 0 or value >= slots.length() then {
        stage1_mir_ssa_lower_fail(fname, "internal: SSA value v" + string(value) + " is out of range during lowering")
    }
    let slot = slots[value]
    if slot < 0 then {
        stage1_mir_ssa_lower_fail(fname, "internal: SSA value v" + string(value) + " has no MIR slot")
    }
    return slot
}

// ---------------------------------------------------------------- CFG / liveness / interference

function stage1_mir_ssa_lower_term_succ_labels(term: Stage1MirSsaTerm) -> [integer] {
    let mutable out: [integer] = []
    when term is {
        Stage1MirSsaTerm.st_jump(target: t) => {
            out.push(t)
        }
        Stage1MirSsaTerm.st_jump_if_true(cond: _c, target: t, fallthrough: f) => {
            out.push(t)
            if f != t then {
                out.push(f)
            }
        }
        Stage1MirSsaTerm.st_jump_if_false(cond: _c, target: t, fallthrough: f) => {
            out.push(t)
            if f != t then {
                out.push(f)
            }
        }
        Stage1MirSsaTerm.st_return(value: _v) => { }
        Stage1MirSsaTerm.st_trap(message: _m) => { }
    }
    return out
}

function stage1_mir_ssa_lower_succ_indices(func: Stage1MirSsaFunc, labels: [integer], fname: string) -> [[integer]] {
    let nb = func.sf_blocks.length()
    let mutable out: [[integer]] = []
    let mutable bi = 0
    while bi < nb {
        let blk = func.sf_blocks[bi]
        let mutable row: [integer] = []
        when blk.sb_term is {
            Option.some(value: term) => {
                let labels_succ = stage1_mir_ssa_lower_term_succ_labels(term)
                let mutable si = 0
                while si < labels_succ.length() {
                    let target_bi = stage1_mir_ssa_lower_find_label_index(labels, labels_succ[si])
                    if target_bi < 0 then {
                        stage1_mir_ssa_lower_fail(fname, "internal: block L" + string(blk.sb_label) + " targets missing block L" + string(labels_succ[si]))
                    }
                    if not stage1_mir_ssa_lower_list_contains(row, target_bi) then {
                        row.push(target_bi)
                    }
                    si += 1
                }
            }
            Option.none => {
                stage1_mir_ssa_lower_fail(fname, "internal: block L" + string(blk.sb_label) + " has no terminator")
            }
        }
        out.push(row)
        bi += 1
    }
    return out
}

function stage1_mir_ssa_lower_compute_liveness(func: Stage1MirSsaFunc, labels: [integer], succ_indices: [[integer]], nvals: integer, fname: string) -> Stage1MirSsaLowerLiveness {
    let nb = func.sf_blocks.length()
    let mutable live_in: [[boolean]] = []
    let mutable live_out: [[boolean]] = []
    let mutable bi = 0
    while bi < nb {
        live_in.push(stage1_mir_ssa_lower_bool_list(nvals, false))
        live_out.push(stage1_mir_ssa_lower_bool_list(nvals, false))
        bi += 1
    }
    let mutable changed = true
    let mutable iter = 0
    let max_iter = nb * (nvals + 1) + nb + 32
    while changed and iter < max_iter {
        changed = false
        bi = 0
        while bi < nb {
            let blk = func.sf_blocks[bi]
            let mutable new_out = stage1_mir_ssa_lower_bool_list(nvals, false)
            let succs = succ_indices[bi]
            let mutable si = 0
            while si < succs.length() {
                let sbi = succs[si]
                let s_in = live_in[sbi]
                let mutable v = 0
                while v < nvals {
                    if s_in[v] then {
                        new_out[v] = true
                    }
                    v += 1
                }
                let sblk = func.sf_blocks[sbi]
                let mutable qi = 0
                while qi < sblk.sb_phis.length() {
                    let phi = sblk.sb_phis[qi]
                    let mutable found = false
                    let mutable ai = 0
                    while ai < phi.sp_incoming.length() {
                        if phi.sp_incoming[ai].spa_pred == labels[bi] then {
                            let iv = phi.sp_incoming[ai].spa_value
                            if iv < 0 or iv >= nvals then {
                                stage1_mir_ssa_lower_fail(fname, "internal: phi incoming value v" + string(iv) + " is out of range")
                            }
                            new_out[iv] = true
                            found = true
                        }
                        ai += 1
                    }
                    if not found then {
                        stage1_mir_ssa_lower_fail(fname, "internal: phi in L" + string(sblk.sb_label) + " has no incoming entry for predecessor L" + string(labels[bi]))
                    }
                    qi += 1
                }
                si += 1
            }

            let mutable live = stage1_mir_ssa_lower_copy_bools(new_out)
            when blk.sb_term is {
                Option.some(value: term) => {
                    let uses = stage1_mir_ssa_term_uses(term)
                    let mutable ui = 0
                    while ui < uses.length() {
                        let u = uses[ui]
                        if u >= 0 and u < nvals then {
                            live[u] = true
                        }
                        ui += 1
                    }
                }
                Option.none => {
                    stage1_mir_ssa_lower_fail(fname, "internal: block L" + string(blk.sb_label) + " has no terminator")
                }
            }
            let mutable ii = blk.sb_instrs.length() - 1
            while ii >= 0 {
                let instr = blk.sb_instrs[ii]
                when stage1_mir_ssa_instr_def(instr) is {
                    Option.some(value: d) => {
                        if d >= 0 and d < nvals then {
                            live[d] = false
                        }
                    }
                    Option.none => { }
                }
                let uses = stage1_mir_ssa_instr_uses(instr)
                let mutable ui = 0
                while ui < uses.length() {
                    let u = uses[ui]
                    if u >= 0 and u < nvals then {
                        live[u] = true
                    }
                    ui += 1
                }
                ii -= 1
            }
            // Phi destinations are defined at block entry, not flowing in from
            // predecessors as ordinary live-in values.
            let mutable qi = 0
            while qi < blk.sb_phis.length() {
                let d = blk.sb_phis[qi].sp_dst
                if d >= 0 and d < nvals then {
                    live[d] = false
                }
                qi += 1
            }

            let mutable same = true
            let mutable v = 0
            while v < nvals {
                if live[v] != live_in[bi][v] then {
                    same = false
                }
                if new_out[v] != live_out[bi][v] then {
                    same = false
                }
                v += 1
            }
            if not same then {
                live_in[bi] = live
                live_out[bi] = new_out
                changed = true
            }
            bi += 1
        }
        iter += 1
    }
    return Stage1MirSsaLowerLiveness(ll_live_in: live_in, ll_live_out: live_out)
}

function stage1_mir_ssa_lower_add_edge(mutable edges: [[integer]], a: integer, b: integer) {
    if a == b or a < 0 or b < 0 then {
        return
    }
    if a >= edges.length() or b >= edges.length() then {
        return
    }
    let mutable la = edges[a]
    if stage1_mir_ssa_lower_list_contains(la, b) then {
        return
    }
    la.push(b)
    edges[a] = la
    let mutable lb = edges[b]
    lb.push(a)
    edges[b] = lb
}

function stage1_mir_ssa_lower_add_clique(mutable edges: [[integer]], live: [boolean], nvals: integer) {
    let mutable i = 0
    while i < nvals {
        if live[i] then {
            let mutable j = i + 1
            while j < nvals {
                if live[j] then {
                    stage1_mir_ssa_lower_add_edge(edges, i, j)
                }
                j += 1
            }
        }
        i += 1
    }
}

function stage1_mir_ssa_lower_build_interference(func: Stage1MirSsaFunc, liveness: Stage1MirSsaLowerLiveness, nvals: integer, fname: string) -> [[integer]] {
    let mutable edges: [[integer]] = []
    let mutable i = 0
    while i < nvals {
        edges.push([])
        i += 1
    }
    let nb = func.sf_blocks.length()
    let mutable bi = 0
    while bi < nb {
        let blk = func.sf_blocks[bi]
        let mutable live = stage1_mir_ssa_lower_copy_bools(liveness.ll_live_out[bi])
        when blk.sb_term is {
            Option.some(value: term) => {
                let uses = stage1_mir_ssa_term_uses(term)
                let mutable ui = 0
                while ui < uses.length() {
                    let u = uses[ui]
                    if u >= 0 and u < nvals then {
                        live[u] = true
                    }
                    ui += 1
                }
            }
            Option.none => {
                stage1_mir_ssa_lower_fail(fname, "internal: block L" + string(blk.sb_label) + " has no terminator")
            }
        }
        let mutable ii = blk.sb_instrs.length() - 1
        while ii >= 0 {
            let instr = blk.sb_instrs[ii]
            let mutable def_value = -1
            when stage1_mir_ssa_instr_def(instr) is {
                Option.some(value: d) => {
                    def_value = d
                }
                Option.none => { }
            }
            if def_value >= 0 and def_value < nvals then {
                let mutable u = 0
                while u < nvals {
                    if u != def_value and live[u] then {
                        stage1_mir_ssa_lower_add_edge(edges, def_value, u)
                    }
                    u += 1
                }
            }
            if def_value >= 0 and def_value < nvals then {
                live[def_value] = false
            }
            let uses = stage1_mir_ssa_instr_uses(instr)
            let mutable ui = 0
            while ui < uses.length() {
                let u = uses[ui]
                if u >= 0 and u < nvals then {
                    live[u] = true
                }
                ui += 1
            }
            ii -= 1
        }
        // Values live at instruction start are simultaneously live (including
        // values defined on disjoint predecessor paths that meet at a merge).
        stage1_mir_ssa_lower_add_clique(edges, live, nvals)
        // Phi destinations are defined simultaneously at block entry and must
        // not share a slot with each other or with live-in values.
        let phis = blk.sb_phis
        let mutable pi = 0
        while pi < phis.length() {
            let d = phis[pi].sp_dst
            if d >= 0 and d < nvals then {
                let mutable u = 0
                while u < nvals {
                    if u != d and live[u] then {
                        stage1_mir_ssa_lower_add_edge(edges, d, u)
                    }
                    u += 1
                }
                let mutable pj = 0
                while pj < phis.length() {
                    if pj != pi then {
                        let d2 = phis[pj].sp_dst
                        if d2 >= 0 and d2 < nvals then {
                            stage1_mir_ssa_lower_add_edge(edges, d, d2)
                        }
                    }
                    pj += 1
                }
            }
            pi += 1
        }
        bi += 1
    }
    return edges
}

// ---------------------------------------------------------------- slot allocation

function stage1_mir_ssa_lower_init_alloc(values: [Stage1MirSsaValue], nvals: integer, template_opt: Option<Stage1MirFunc>) -> Stage1MirSsaLowerAlloc {
    let mutable kinds: [Stage1MirKind] = []
    let mutable claimed: [boolean] = []
    let mutable next_slot = 0
    let mutable use_template = false
    when template_opt is {
        Option.some(value: tf) => {
            let tv = tf.mf_values
            let n = tv.length()
            let mutable k = 0
            while k < n {
                kinds.push(Stage1MirKind.mk_int)
                claimed.push(true)
                k += 1
            }
            k = 0
            while k < n {
                let v = tv[k]
                if v.mv_id >= 0 and v.mv_id < n then {
                    kinds[v.mv_id] = v.mv_kind
                }
                k += 1
            }
            next_slot = n
            use_template = true
        }
        Option.none => { }
    }
    if not use_template then {
        let mutable max_slot = -1
        let mutable i = 0
        while i < nvals {
            let s = values[i].sv_slot
            if s > max_slot then {
                max_slot = s
            }
            i += 1
        }
        let n = max_slot + 1
        let mutable k = 0
        while k < n {
            kinds.push(Stage1MirKind.mk_int)
            claimed.push(false)
            k += 1
        }
        i = 0
        while i < nvals {
            let v = values[i]
            let s = v.sv_slot
            if s >= 0 and s < n then {
                if not claimed[s] then {
                    kinds[s] = v.sv_kind
                    claimed[s] = true
                } else if not stage1_mir_ssa_lower_kind_equal(kinds[s], v.sv_kind) then {
                    // Conflicting kinds for the same originating slot: keep
                    // the first claimed kind; this value gets a fresh slot.
                }
            }
            i += 1
        }
        next_slot = n
    }
    return Stage1MirSsaLowerAlloc(
        la_kinds: kinds,
        la_claimed: claimed,
        la_next: next_slot,
        la_value_slot: stage1_mir_ssa_lower_int_list(nvals, -1))
}

function stage1_mir_ssa_lower_alloc_fresh(mutable st: Stage1MirSsaLowerAlloc, kind: Stage1MirKind) -> integer {
    let slot = st.la_next
    let mutable ks = st.la_kinds
    ks.push(kind)
    st.la_kinds = ks
    let mutable cs = st.la_claimed
    cs.push(true)
    st.la_claimed = cs
    st.la_next = slot + 1
    return slot
}

function stage1_mir_ssa_lower_slot_ok(st: Stage1MirSsaLowerAlloc, value: integer, slot: integer, kind: Stage1MirKind, edges: [[integer]]) -> boolean {
    if slot < 0 or slot >= st.la_kinds.length() then {
        return false
    }
    if not stage1_mir_ssa_lower_kind_equal(st.la_kinds[slot], kind) then {
        return false
    }
    let elist = edges[value]
    let mutable i = 0
    while i < elist.length() {
        let u = elist[i]
        if u >= 0 and u < st.la_value_slot.length() then {
            if st.la_value_slot[u] == slot then {
                return false
            }
        }
        i += 1
    }
    return true
}

function stage1_mir_ssa_lower_alloc_param(mutable st: Stage1MirSsaLowerAlloc, value: integer, kind: Stage1MirKind, preferred: integer, edges: [[integer]], mutable param_slots: [integer]) -> integer {
    let mutable chosen = -1
    if preferred >= 0 and preferred < st.la_kinds.length() and not stage1_mir_ssa_lower_list_contains(param_slots, preferred) and stage1_mir_ssa_lower_slot_ok(st, value, preferred, kind, edges) then {
        chosen = preferred
    }
    if chosen < 0 then {
        chosen = stage1_mir_ssa_lower_alloc_fresh(st, kind)
    }
    st.la_value_slot[value] = chosen
    param_slots.push(chosen)
    return chosen
}

function stage1_mir_ssa_lower_alloc_value(mutable st: Stage1MirSsaLowerAlloc, value: integer, kind: Stage1MirKind, preferred: integer, edges: [[integer]]) -> integer {
    let mutable chosen = -1
    if preferred >= 0 and stage1_mir_ssa_lower_slot_ok(st, value, preferred, kind, edges) then {
        chosen = preferred
    }
    if chosen < 0 then {
        chosen = stage1_mir_ssa_lower_alloc_fresh(st, kind)
    }
    st.la_value_slot[value] = chosen
    return chosen
}

// ---------------------------------------------------------------- parallel copies

function stage1_mir_ssa_lower_parallel_copies(mutable st: Stage1MirSsaLowerAlloc, mutable copies: [Stage1MirSsaLowerCopy], fname: string) -> [Stage1MirInstr] {
    let mutable out: [Stage1MirInstr] = []
    let n = copies.length()
    let mutable active = stage1_mir_ssa_lower_bool_list(n, true)
    let mutable remaining = n
    let mutable i = 0
    while i < n {
        if copies[i].lc_dst == copies[i].lc_src then {
            active[i] = false
            remaining -= 1
        }
        i += 1
    }
    let mutable guard = 0
    let max_steps = n * 2 + 8
    while remaining > 0 and guard < max_steps {
        guard += 1
        let mutable pick = -1
        i = 0
        while i < n and pick < 0 {
            if active[i] then {
                let d = copies[i].lc_dst
                let mutable used_as_source = false
                let mutable j = 0
                while j < n {
                    if active[j] and j != i and copies[j].lc_src == d then {
                        used_as_source = true
                    }
                    j += 1
                }
                if not used_as_source then {
                    pick = i
                }
            }
            i += 1
        }
        if pick >= 0 then {
            let c = copies[pick]
            out.push(Stage1MirInstr.mi_copy(dst: c.lc_dst, src: c.lc_src))
            active[pick] = false
            remaining -= 1
        } else {
            let mutable first = -1
            let mutable k = 0
            while k < n and first < 0 {
                if active[k] then {
                    first = k
                }
                k += 1
            }
            if first < 0 then {
                remaining = 0
            } else {
                let c = copies[first]
                let temp = stage1_mir_ssa_lower_alloc_fresh(st, c.lc_kind)
                out.push(Stage1MirInstr.mi_copy(dst: temp, src: c.lc_dst))
                let mutable j = 0
                while j < n {
                    if active[j] and copies[j].lc_src == c.lc_dst then {
                        copies[j].lc_src = temp
                    }
                    j += 1
                }
            }
        }
    }
    if remaining > 0 then {
        stage1_mir_ssa_lower_fail(fname, "internal: parallel copy sequentialization did not converge")
    }
    return out
}

// ---------------------------------------------------------------- instruction / terminator conversion

function stage1_mir_ssa_lower_instr(instr: Stage1MirSsaInstr, slots: [integer], fname: string) -> Stage1MirInstr {
    when instr is {
        Stage1MirSsaInstr.si_const_int(dst: d, value: v) => {
            return Stage1MirInstr.mi_const_int(dst: stage1_mir_ssa_lower_slot_of(slots, d, fname), value: v)
        }
        Stage1MirSsaInstr.si_const_bool(dst: d, value: v) => {
            return Stage1MirInstr.mi_const_bool(dst: stage1_mir_ssa_lower_slot_of(slots, d, fname), value: v)
        }
        Stage1MirSsaInstr.si_const_float_bits(dst: d, bits: b) => {
            return Stage1MirInstr.mi_const_float_bits(dst: stage1_mir_ssa_lower_slot_of(slots, d, fname), bits: b)
        }
        Stage1MirSsaInstr.si_copy(dst: d, src: s) => {
            return Stage1MirInstr.mi_copy(
                dst: stage1_mir_ssa_lower_slot_of(slots, d, fname),
                src: stage1_mir_ssa_lower_slot_of(slots, s, fname))
        }
        Stage1MirSsaInstr.si_unary(dst: d, op: op, src: s) => {
            return Stage1MirInstr.mi_unary(
                dst: stage1_mir_ssa_lower_slot_of(slots, d, fname),
                op: op,
                src: stage1_mir_ssa_lower_slot_of(slots, s, fname))
        }
        Stage1MirSsaInstr.si_binary(dst: d, op: op, left: l, right: r) => {
            return Stage1MirInstr.mi_binary(
                dst: stage1_mir_ssa_lower_slot_of(slots, d, fname),
                op: op,
                left: stage1_mir_ssa_lower_slot_of(slots, l, fname),
                right: stage1_mir_ssa_lower_slot_of(slots, r, fname))
        }
        Stage1MirSsaInstr.si_convert(dst: d, src: s, op: op) => {
            return Stage1MirInstr.mi_convert(
                dst: stage1_mir_ssa_lower_slot_of(slots, d, fname),
                src: stage1_mir_ssa_lower_slot_of(slots, s, fname),
                op: op)
        }
        Stage1MirSsaInstr.si_call(dst: dst, callee: callee, args: args) => {
            let mutable mapped_args: [integer] = []
            let mutable ai = 0
            while ai < args.length() {
                mapped_args.push(stage1_mir_ssa_lower_slot_of(slots, args[ai], fname))
                ai += 1
            }
            let mutable mapped_dst: Option<integer> = Option.none
            when dst is {
                Option.some(value: d) => {
                    mapped_dst = Option.some(value: stage1_mir_ssa_lower_slot_of(slots, d, fname))
                }
                Option.none => { }
            }
            return Stage1MirInstr.mi_call(dst: mapped_dst, callee: callee, args: mapped_args)
        }
    }
    stage1_mir_ssa_lower_fail(fname, "internal: unreachable SSA instruction")
    return Stage1MirInstr.mi_const_int(dst: 0, value: 0)
}

function stage1_mir_ssa_lower_redirect(redirects: [Stage1MirSsaLowerEdge], label: integer) -> integer {
    let mutable i = 0
    while i < redirects.length() {
        if redirects[i].le_from == label then {
            return redirects[i].le_to
        }
        i += 1
    }
    return label
}

function stage1_mir_ssa_lower_term(term: Stage1MirSsaTerm, slots: [integer], redirects: [Stage1MirSsaLowerEdge], fname: string) -> Stage1MirTerminator {
    when term is {
        Stage1MirSsaTerm.st_jump(target: t) => {
            return Stage1MirTerminator.mt_jump(target: stage1_mir_ssa_lower_redirect(redirects, t))
        }
        Stage1MirSsaTerm.st_jump_if_true(cond: c, target: t, fallthrough: f) => {
            return Stage1MirTerminator.mt_jump_if_true(
                cond: stage1_mir_ssa_lower_slot_of(slots, c, fname),
                target: stage1_mir_ssa_lower_redirect(redirects, t),
                fallthrough: stage1_mir_ssa_lower_redirect(redirects, f))
        }
        Stage1MirSsaTerm.st_jump_if_false(cond: c, target: t, fallthrough: f) => {
            return Stage1MirTerminator.mt_jump_if_false(
                cond: stage1_mir_ssa_lower_slot_of(slots, c, fname),
                target: stage1_mir_ssa_lower_redirect(redirects, t),
                fallthrough: stage1_mir_ssa_lower_redirect(redirects, f))
        }
        Stage1MirSsaTerm.st_return(value: value) => {
            when value is {
                Option.some(value: s) => {
                    return Stage1MirTerminator.mt_return(value: Option.some(value: stage1_mir_ssa_lower_slot_of(slots, s, fname)))
                }
                Option.none => {
                    return Stage1MirTerminator.mt_return(value: Option.none)
                }
            }
        }
        Stage1MirSsaTerm.st_trap(message: message) => {
            return Stage1MirTerminator.mt_trap(message: message)
        }
    }
    stage1_mir_ssa_lower_fail(fname, "internal: unreachable SSA terminator")
    return Stage1MirTerminator.mt_trap(message: "")
}

// ---------------------------------------------------------------- function / program lowering

function stage1_mir_ssa_lower_func(func: Stage1MirSsaFunc, template_opt: Option<Stage1MirFunc>) -> Stage1MirFunc {
    let fname = func.sf_name
    let nvals = func.sf_values.length()
    let kinds = stage1_mir_ssa_lower_kinds_of(func.sf_values, nvals, fname)
    let values = stage1_mir_ssa_lower_values_by_id(func.sf_values, nvals, fname)
    let nb = func.sf_blocks.length()
    if nb == 0 then {
        stage1_mir_ssa_lower_fail(fname, "internal: function has no blocks")
    }
    let mutable labels: [integer] = []
    let mutable bi = 0
    while bi < nb {
        labels.push(func.sf_blocks[bi].sb_label)
        bi += 1
    }
    let succ_indices = stage1_mir_ssa_lower_succ_indices(func, labels, fname)
    let liveness = stage1_mir_ssa_lower_compute_liveness(func, labels, succ_indices, nvals, fname)
    let edges = stage1_mir_ssa_lower_build_interference(func, liveness, nvals, fname)

    let mutable alloc = stage1_mir_ssa_lower_init_alloc(values, nvals, template_opt)
    let mutable param_slots: [integer] = []
    let mutable params_out: [Stage1MirParam] = []
    let mutable pi = 0
    while pi < func.sf_params.length() {
        let p = func.sf_params[pi]
        let pv = p.ssp_value
        if pv < 0 or pv >= nvals then {
            stage1_mir_ssa_lower_fail(fname, "internal: parameter references out-of-range SSA value v" + string(pv))
        }
        let slot = stage1_mir_ssa_lower_alloc_param(alloc, pv, kinds[pv], values[pv].sv_slot, edges, param_slots)
        params_out.push(Stage1MirParam(mp_value: slot, mp_name: p.ssp_name))
        pi += 1
    }
    let mutable v = 0
    while v < nvals {
        if alloc.la_value_slot[v] < 0 then {
            stage1_mir_ssa_lower_alloc_value(alloc, v, kinds[v], values[v].sv_slot, edges)
        }
        v += 1
    }

    let mutable max_label = 0
    bi = 0
    while bi < nb {
        if labels[bi] > max_label then {
            max_label = labels[bi]
        }
        bi += 1
    }
    if max_label == 9223372036854775807 then {
        stage1_mir_ssa_lower_fail(fname, "block label space exhausted while lowering SSA")
    }
    let mutable next_label = max_label + 1
    let mutable redirects_all: [[Stage1MirSsaLowerEdge]] = []
    bi = 0
    while bi < nb {
        redirects_all.push([])
        bi += 1
    }
    let mutable edge_blocks: [Stage1MirBlock] = []

    bi = 0
    while bi < nb {
        let blk = func.sf_blocks[bi]
        let mutable term_opt: Option<Stage1MirSsaTerm> = Option.none
        when blk.sb_term is {
            Option.some(value: t) => {
                term_opt = Option.some(value: t)
            }
            Option.none => {
                stage1_mir_ssa_lower_fail(fname, "internal: block L" + string(blk.sb_label) + " has no terminator")
            }
        }
        when term_opt is {
            Option.some(value: term) => {
                let succ_labels = stage1_mir_ssa_lower_term_succ_labels(term)
                let mutable si = 0
                while si < succ_labels.length() {
                    let s_label = succ_labels[si]
                    let sbi = stage1_mir_ssa_lower_find_label_index(labels, s_label)
                    if sbi < 0 then {
                        stage1_mir_ssa_lower_fail(fname, "internal: missing successor block L" + string(s_label))
                    }
                    let sblk = func.sf_blocks[sbi]
                    if sblk.sb_phis.length() > 0 then {
                        let mutable copies: [Stage1MirSsaLowerCopy] = []
                        let mutable qi = 0
                        while qi < sblk.sb_phis.length() {
                            let phi = sblk.sb_phis[qi]
                            let mutable incoming_value = -1
                            let mutable ai = 0
                            while ai < phi.sp_incoming.length() {
                                if phi.sp_incoming[ai].spa_pred == blk.sb_label then {
                                    incoming_value = phi.sp_incoming[ai].spa_value
                                }
                                ai += 1
                            }
                            if incoming_value < 0 then {
                                stage1_mir_ssa_lower_fail(fname, "internal: phi in L" + string(s_label) + " has no incoming entry from L" + string(blk.sb_label))
                            }
                            let dst_slot = stage1_mir_ssa_lower_slot_of(alloc.la_value_slot, phi.sp_dst, fname)
                            let src_slot = stage1_mir_ssa_lower_slot_of(alloc.la_value_slot, incoming_value, fname)
                            if dst_slot != src_slot then {
                                copies.push(Stage1MirSsaLowerCopy(
                                    lc_dst: dst_slot,
                                    lc_src: src_slot,
                                    lc_kind: alloc.la_kinds[dst_slot]))
                            }
                            qi += 1
                        }
                        if copies.length() > 0 then {
                            let edge_label = next_label
                            next_label += 1
                            let copy_instrs = stage1_mir_ssa_lower_parallel_copies(alloc, copies, fname)
                            edge_blocks.push(Stage1MirBlock(
                                mb_label: edge_label,
                                mb_instrs: copy_instrs,
                                mb_term: Option.some(value: Stage1MirTerminator.mt_jump(target: s_label))))
                            let mutable rlist = redirects_all[bi]
                            rlist.push(Stage1MirSsaLowerEdge(le_from: s_label, le_to: edge_label))
                            redirects_all[bi] = rlist
                        }
                    }
                    si += 1
                }
            }
            Option.none => { }
        }
        bi += 1
    }

    let mutable out_blocks: [Stage1MirBlock] = []
    bi = 0
    while bi < nb {
        let blk = func.sf_blocks[bi]
        let mutable instrs: [Stage1MirInstr] = []
        let mutable ii = 0
        while ii < blk.sb_instrs.length() {
            instrs.push(stage1_mir_ssa_lower_instr(blk.sb_instrs[ii], alloc.la_value_slot, fname))
            ii += 1
        }
        let mutable mir_term_opt: Option<Stage1MirTerminator> = Option.none
        when blk.sb_term is {
            Option.some(value: term) => {
                mir_term_opt = Option.some(value: stage1_mir_ssa_lower_term(term, alloc.la_value_slot, redirects_all[bi], fname))
            }
            Option.none => {
                stage1_mir_ssa_lower_fail(fname, "internal: block L" + string(blk.sb_label) + " has no terminator")
            }
        }
        out_blocks.push(Stage1MirBlock(
            mb_label: blk.sb_label,
            mb_instrs: instrs,
            mb_term: mir_term_opt))
        bi += 1
    }
    let mutable ei = 0
    while ei < edge_blocks.length() {
        out_blocks.push(edge_blocks[ei])
        ei += 1
    }

    let mutable mir_values: [Stage1MirValue] = []
    let mutable vi = 0
    while vi < alloc.la_kinds.length() {
        mir_values.push(Stage1MirValue(mv_id: vi, mv_kind: alloc.la_kinds[vi]))
        vi += 1
    }
    return Stage1MirFunc(
        mf_name: fname,
        mf_params: params_out,
        mf_values: mir_values,
        mf_blocks: out_blocks,
        mf_ret_kind: func.sf_ret_kind)
}

function stage1_mir_ssa_lower_program(ssa: Stage1MirSsaProgram, template_opt: Option<Stage1MirProgram>) -> Result<Stage1MirProgram, Stage1MirSsaError> {
    try {
        let mutable funcs: [Stage1MirFunc] = []
        let mutable i = 0
        while i < ssa.ssa_functions.length() {
            let sf = ssa.ssa_functions[i]
            let mutable tf_opt: Option<Stage1MirFunc> = Option.none
            when template_opt is {
                Option.some(value: tprog) => {
                    when stage1_mir.find_func(tprog, sf.sf_name) is {
                        Option.some(value: tf) => {
                            tf_opt = Option.some(value: tf)
                        }
                        Option.none => { }
                    }
                }
                Option.none => { }
            }
            funcs.push(stage1_mir_ssa_lower_func(sf, tf_opt))
            i += 1
        }
        let out = Stage1MirProgram(mir_functions: funcs, mir_main: ssa.ssa_main)
        when stage1_mir.verify_program(out) is {
            Result.error(problem: e) => {
                return Result.error(problem: Stage1MirSsaError.ssa_lower_failed(
                    func: "",
                    message: "lowered MIR failed verification: " + stage1_mir.error_text(e)))
            }
            Result.ok(value: _) => { }
        }
        return Result.ok(value: out)
    } catch e: Stage1MirSsaError {
        return Result.error(problem: e)
    }
    return Result.error(problem: Stage1MirSsaError.ssa_lower_failed(func: "", message: "unreachable"))
}

// ---------------------------------------------------------------- public API

function stage1_mir_ssa_lower_to_mir(ssa: Stage1MirSsaProgram) -> Result<Stage1MirProgram, Stage1MirSsaError> {
    when stage1_mir_ssa.verify_program(ssa) is {
        Result.error(problem: e) => {
            return Result.error(problem: e)
        }
        Result.ok(value: _) => { }
    }
    return stage1_mir_ssa_lower_program(ssa, Option.none)
}

function stage1_mir_ssa_lower_to_mir_with_template(ssa: Stage1MirSsaProgram, template: Stage1MirProgram) -> Result<Stage1MirProgram, Stage1MirSsaError> {
    when stage1_mir_ssa.verify_program(ssa) is {
        Result.error(problem: e) => {
            return Result.error(problem: e)
        }
        Result.ok(value: _) => { }
    }
    when stage1_mir.verify_program(template) is {
        Result.error(problem: e) => {
            return Result.error(problem: Stage1MirSsaError.ssa_invalid_mir(message: stage1_mir.error_text(e)))
        }
        Result.ok(value: _) => { }
    }
    return stage1_mir_ssa_lower_program(ssa, Option.some(value: template))
}
