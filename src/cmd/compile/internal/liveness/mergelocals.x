// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/liveness/mergelocals.go
module liveness

import cmd.compile.internal.base
import cmd.compile.internal.bitvec
import cmd.compile.internal.ir
import cmd.compile.internal.ssa
import cmd.internal.src
import fmt
import os
import path.filepath
import slices
import sort
import strings

// MergeLocalsState encapsulates information about which AUTO
// (stack-allocated) variables within a function can be safely
// merged/overlapped, e.g. share a stack slot with some other auto).
// An instance of MergeLocalsState is produced by MergeLocals() below
// and then consumed in ssagen.AllocFrame. The map 'partition'
// contains entries of the form <N,SL> where N is an *ir.Name and SL
// is a slice holding the indices (within 'vars') of other variables
// that share the same slot, specifically the slot of the first
// element in the partition, which we'll call the "leader". For
// example, if a function contains five variables where v1/v2/v3 are
// safe to overlap and v4/v5 are safe to overlap, the MergeLocalsState
// content might look like
// vars: [v1, v2, v3, v4, v5]
// partition: v1 -> [1, 0, 2], v2 -> [1, 0, 2], v3 -> [1, 0, 2]
// v4 -> [3, 4], v5 -> [3, 4]
// A nil MergeLocalsState indicates that no local variables meet the
// necessary criteria for overlap.
export struct MergeLocalsState {
    vars: [&ir::Name],
    partition: {&ir::Name: [integer]},
}

// CandRegion is a sub-range (start, end) corresponding to an interval
// [st,en] within the list of candidate variables.
struct CandRegion {
    st: integer,
    en: integer,
}

// Cstate holds state information we'll need during the analysis
// phase of stack slot merging but can be discarded when the analysis
// is done.
struct Cstate {
    fn: &ir::Func,
    f: &ssa::Func,
    lv: &Liveness,
    cands: [&ir::Name],
    name_to_slot: {&ir::Name: int32},
    regions: [CandRegion],
    indirect_ue: {ssa::ID: [&ir::Name]},
    ivs: [Intervals],
    hash_deselected: {&ir::Name: boolean},
    trace: integer,
}

// merge_locals analyzes the specified ssa function f to determine which
// of its auto variables can safely share the same stack slot, returning
// a state object that describes how the overlap should be done.
export function merge_locals(mutable fn: &ir::Func, f: &ssa::Func) -> &MergeLocalsState {
    let mutable cs = &Cstate { fn: fn, f: f, trace: base::debug.merge_locals_trace }
    cs.collect_merge_candidates()
    if cs.regions.length() == 0 {
        return nil
    }
    cs.lv = newliveness(fn, f, cs.cands, cs.name_to_slot, 0)
    cs.lv.conservative_writes = true
    cs.lv.prologue()
    cs.lv.solve()
    cs.compute_intervals()
    let mutable rv = cs.perform_merging()
    {
        let err = rv.check()
        if err != nil {
            base::fatalf_at(fn.mini_node.pos(), "invalid mergelocals state: %v", err)
        }
    }
    return rv
}

// MergeLocalsState.subsumed returns whether variable n is subsumed, e.g. appears
// in an overlap position but is not the leader in that partition.
export function (mls: &MergeLocalsState).subsumed(n: &ir::Name) -> boolean {
    {
        let (sl, ok) = mls.partition[n]
        if ok and mls.vars[sl[0]] != n {
            return true
        }
    }
    return false
}

// MergeLocalsState.is_leader returns whether a variable n is the leader (first element)
// in a sharing partition.
export function (mls: &MergeLocalsState).is_leader(n: &ir::Name) -> boolean {
    {
        let (sl, ok) = mls.partition[n]
        if ok and mls.vars[sl[0]] == n {
            return true
        }
    }
    return false
}

// MergeLocalsState.leader returns the leader variable for subsumed var n.
export function (mls: &MergeLocalsState).leader(n: &ir::Name) -> &ir::Name {
    {
        let (sl, ok) = mls.partition[n]
        if ok {
            if mls.vars[sl[0]] == n {
                panic("variable is not subsumed")
            }
            return mls.vars[sl[0]]
        }
    }
    panic("not a merge candidate")
}

// MergeLocalsState.followers writes a list of the followers for leader n into the slice tmp.
export function (mls: &MergeLocalsState).followers(n: &ir::Name, mutable tmp: [&ir::Name]) -> [&ir::Name] {
    tmp = tmp[..<0]
    let (sl, ok) = mls.partition[n]
    if not ok {
        panic("no entry for leader")
    }
    if mls.vars[sl[0]] != n {
        panic("followers invoked on subsumed var")
    }
    for k in sl[1..] {
        tmp = tmp.appending(mls.vars[k])
    }
    slices::sort_stable_func(tmp, function(mutable a: &ir::Name, mutable b: &ir::Name) -> integer {
        return strings::compare(a.sym().name, b.sym().name)
    })
    return tmp
}

// MergeLocalsState.est_savings returns the estimated reduction in stack size (number of bytes) for
// the given merge locals state via a pair of ints, the first for non-pointer types and the second for pointer types.
export function (mutable mls: &MergeLocalsState).est_savings() -> (integer, integer) {
    let mutable totnp = 0
    let mutable totp = 0
    for n in mls.partition.keys() {
        if mls.subsumed(n) {
            let sz = n.mini_expr.type().size() as integer
            if n.mini_expr.type().has_pointers() {
                totp += sz
            } else {
                totnp += sz
            }
        }
    }
    return (totnp, totp)
}

// MergeLocalsState.check tests for various inconsistencies and problems in mls,
// returning an error if any problems are found.
function (mutable mls: &MergeLocalsState).check() -> Error {
    if mls == nil {
        return nil
    }
    let mutable used = ({integer: boolean})::new()
    let mutable seenv = ({&ir::Name: integer})::new()
    for (ii, v) in mls.vars {
        {
            let (prev, ok) = seenv[v]
            if ok {
                return fmt::errorf("duplicate var %q in vslots: %d and %d\n", v.sym().name, ii, prev)
            }
        }
        seenv[v] = ii
    }
    for (k, sl) in mls.partition {
        if sl.length() < 2 {
            return fmt::errorf("k=%q v=%+v slice len %d invalid", k.sym().name, sl, sl.length())
        }
        for (i, v) in sl {
            if v < 0 or v > mls.vars.length() - 1 {
                return fmt::errorf("k=%q v=+%v slpos %d vslot %d out of range of m.v", k.sym().name, sl, i, v)
            }
        }
    }
    for (k, sl) in mls.partition {
        let mutable foundk = false
        for (i, v) in sl {
            let mutable vv = mls.vars[v]
            if i == 0 {
                if not mls.is_leader(vv) {
                    return fmt::errorf("k=%s v=+%v slpos 0 vslot %d IsLeader(%q) is false should be true", k.sym().name, sl, v, vv.sym().name)
                }
            } else {
                if not mls.subsumed(vv) {
                    return fmt::errorf("k=%s v=+%v slpos %d vslot %d Subsumed(%q) is false should be true", k.sym().name, sl, i, v, vv.sym().name)
                }
                if mls.leader(vv) != mls.vars[sl[0]] {
                    return fmt::errorf("k=%s v=+%v slpos %d vslot %d Leader(%q) got %v want %v", k.sym().name, sl, i, v, vv.sym().name, mls.leader(vv), mls.vars[sl[0]])
                }
            }
            if vv == k {
                foundk = true
                if used[v] {
                    return fmt::errorf("k=%s v=+%v val slice used violation at slpos %d vslot %d", k.sym().name, sl, i, v)
                }
                used[v] = true
            }
        }
        if not foundk {
            return fmt::errorf("k=%s v=+%v slice value missing k", k.sym().name, sl)
        }
        let mutable vl = mls.vars[sl[0]]
        for v in sl[1..] {
            let mutable vv = mls.vars[v]
            if vv.mini_expr.type().size() > vl.mini_expr.type().size() {
                return fmt::errorf("k=%s v=+%v follower %s size %d larger than leader %s size %d", k.sym().name, sl, vv.sym().name, vv.mini_expr.type().size(), vl.sym().name, vl.mini_expr.type().size())
            }
            if vv.mini_expr.type().has_pointers() and not vl.mini_expr.type().has_pointers() {
                return fmt::errorf("k=%s v=+%v follower %s hasptr=true but leader %s hasptr=false", k.sym().name, sl, vv.sym().name, vl.sym().name)
            }
            if vv.mini_expr.type().alignment() > vl.mini_expr.type().alignment() {
                return fmt::errorf("k=%s v=+%v follower %s align %d greater than leader %s align %d", k.sym().name, sl, vv.sym().name, vv.mini_expr.type().alignment(), vl.sym().name, vl.mini_expr.type().alignment())
            }
        }
    }
    for i in used.keys() {
        if not used[i] {
            return fmt::errorf("pos %d var %q unused", i, mls.vars[i])
        }
    }
    return nil
}

export function (mls: &MergeLocalsState).string() -> string {
    let mutable leaders: [&ir::Name] = nil
    for (n, sl) in mls.partition {
        if n == mls.vars[sl[0]] {
            leaders = leaders.appending(n)
        }
    }
    slices::sort_func(leaders, function(mutable a: &ir::Name, mutable b: &ir::Name) -> integer {
        return strings::compare(a.sym().name, b.sym().name)
    })
    let mutable sb = strings::Builder {}
    for n in leaders {
        sb.write_string(n.sym().name + ":")
        let sl = mls.partition[n]
        for k in sl[1..] {
            let mutable n = mls.vars[k]
            sb.write_string(" " + n.sym().name)
        }
        sb.write_string("\n")
    }
    return sb.string()
}

// Cstate.collect_merge_candidates visits all of the AUTO vars declared in
// function fn and identifies a list of candidate variables for
// merging / overlapping. On return the "cands" field of cs will be
// filled in with our set of potentially overlappable candidate
// variables, the "regions" field will hold regions/sequence of
// compatible vars within the candidates list, "nameToSlot" field will
// be populated, and the "indirectUE" field will be filled in with
// information about indirect upwards-exposed uses in the func.
function (mutable cs: &Cstate).collect_merge_candidates() {
    let mutable cands: [&ir::Name] = nil
    for n in cs.fn.dcl {
        if not n.used() {
            continue
        }
        if not ssa::is_merge_candidate(n) {
            continue
        }
        cands = cands.appending(n)
    }
    if cands.length() < 2 {
        return
    }
    sort::slice_stable(cands, function(i: integer, j: integer) -> boolean {
        return name_less(cands[i], cands[j])
    })
    if cs.trace > 1 {
        fmt::fprintf(os::stderr, "=-= raw cand list for func %v:\n", cs.fn)
        for i in 0..<cands.length() {
            dump_cand(cands[i], i)
        }
    }
    let (initial, _) = cs.gen_regions(cands)
    if initial.length() < 2 {
        return
    }
    cs.setup_hash_bisection(initial)
    (cs.cands, cs.regions) = cs.populate_indirect_use_table(initial)
    if cs.cands.length() < 2 {
        return
    }
    cs.name_to_slot = ({&ir::Name: int32})::new()
    for (i, n) in cs.cands {
        cs.name_to_slot[n] = i as int32
    }
    if cs.trace > 1 {
        fmt::fprintf(os::stderr, "=-= pruned candidate list for fn %v:\n", cs.fn)
        for i in 0..<cs.cands.length() {
            dump_cand(cs.cands[i], i)
        }
    }
}

// Cstate.gen_regions generates a set of regions within cands corresponding
// to potentially overlappable/mergeable variables.
function (cs: &Cstate).gen_regions(cands: [&ir::Name]) -> ([&ir::Name], [CandRegion]) {
    let mutable pruned: [&ir::Name] = nil
    let mutable regions: [CandRegion] = nil
    let mutable st = 0
    loop {
        let en = next_region(cands, st)
        if en == -1 {
            break
        }
        if st == en {
            st += 1
            continue
        }
        let pst = pruned.length()
        let pen = pst + en - st
        if cs.trace > 1 {
            fmt::fprintf(os::stderr, "=-= addregion st=%d en=%d: add part %d -> %d\n", st, en, pst, pen)
        }
        pruned = pruned.extend(cands[st..<en + 1])
        regions = regions.appending(CandRegion { st: pst, en: pen })
        st = en + 1
    }
    if pruned.length() < 2 {
        return (nil, nil)
    }
    return (pruned, regions)
}

function (cs: &Cstate).dump_func() {
    fmt::fprintf(os::stderr, "=-= mergelocalsdumpfunc %v:\n", cs.fn)
    let mutable ii = 0
    for (k, b) in cs.f.blocks {
        fmt::fprintf(os::stderr, "b%d:\n", k)
        for v in b.values {
            let pos = base::ctxt.pos_table.pos(v.pos)
            fmt::fprintf(os::stderr, "=-= %d L%d|C%d %s\n", ii, pos.rel_line(), pos.rel_col(), v.long_string())
            ii += 1
        }
    }
}

function (mutable cs: &Cstate).dump_func_if_selected() {
    if base::debug.merge_locals_dump_func == "" {
        return
    }
    if not strings::has_suffix(fmt::sprintf("%v", cs.fn), base::debug.merge_locals_dump_func) {
        return
    }
    cs.dump_func()
}

// Cstate.setup_hash_bisection checks to see if any of the candidate
// variables have been de-selected by our hash debug. Here
// we also implement the -d=mergelocalshtrace flag, which turns
// on debug tracing only if we have at least two candidates
// selected by the hash debug for this function.
function (mutable cs: &Cstate).setup_hash_bisection(cands: [&ir::Name]) {
    if base::debug.merge_locals_hash == "" {
        return
    }
    let mutable deselected = ({&ir::Name: boolean})::new()
    let mutable sel_count = 0
    for cand in cands {
        if not base::merge_locals_hash.match_pos_with_info(cand.mini_expr.mini_node.pos(), "mergelocals", nil) {
            deselected[cand] = true
        } else {
            deselected[cand] = false
            sel_count += 1
        }
    }
    if sel_count < cands.length() {
        cs.hash_deselected = deselected
    }
    if base::debug.merge_locals_h_trace != 0 and sel_count >= 2 {
        cs.trace = base::debug.merge_locals_h_trace
    }
}

// Cstate.populate_indirect_use_table creates and populates the "indirectUE" table
// within cs by doing some additional analysis of how the vars in
// cands are accessed in the function.
// It is possible to have situations where a given ir.Name is
// non-address-taken at the source level, but whose address is
// materialized in order to accommodate the needs of
// architecture-dependent operations or one sort or another (examples
// include things like LoweredZero/DuffZero, etc). The issue here is
// that the SymAddr op will show up as touching a variable of
// interest, but the subsequent memory op will not. This is generally
// not an issue for computing whether something is live across a call,
// but it is problematic for collecting the more fine-grained live
// interval info that drives stack slot merging.
// To handle this problem, make a forward pass over each basic block
// looking for instructions of the form vK := SymAddr(N) where N is a
// raw candidate. Create an entry in a map at that point from vK to
// its use count. Continue the walk, looking for uses of vK: when we
// see one, record it in a side table as an upwards exposed use of N.
// Each time we see a use, decrement the use count in the map, and if
// we hit zero, remove the map entry. If we hit the end of the basic
// block and we still have map entries, then evict the name in
// question from the candidate set.
function (mutable cs: &Cstate).populate_indirect_use_table(cands: [&ir::Name]) -> ([&ir::Name], [CandRegion]) {
    let mutable indirect_ue = ({ssa::ID: [&ir::Name]})::new()
    let mutable rawcands = ({&ir::Name: struct {}})::new()
    let mutable pending_uses = ({ssa::ID: NameCount})::new()
    let mutable block_indirect_ue = ({ssa::ID: [&ir::Name]})::new()
    let mutable evicted = ({&ir::Name: boolean})::new()
    for n in cands {
        rawcands[n] = struct {}
    }
    {
        let mutable k = 0
        while k < cs.f.blocks.length() {
            pending_uses.clear()
            block_indirect_ue.clear()
            let b = cs.f.blocks[k]
            for v in b.values {
                {
                    let (mutable n, e) = affected_var(v)
                    if n != nil {
                        {
                            let (_, ok) = rawcands[n]
                            if ok {
                                if e & ssa::SYM_ADDR != 0 and v.uses != 0 {
                                    {
                                        let (_, ok) = pending_uses[v.id]
                                        if ok {
                                            base::fatalf_at(v.pos, "internal error: apparent multiple defs for SSA value %d", v.id)
                                        }
                                    }
                                    pending_uses[v.id] = NameCount { n: n, count: v.uses }
                                    if cs.trace > 2 {
                                        fmt::fprintf(os::stderr, "=-= SymAddr(%s) on %s\n", n.sym().name, v.long_string())
                                    }
                                }
                            }
                        }
                    }
                }
                for (idx, arg) in v.args {
                    {
                        let (mutable nc, ok) = pending_uses[arg.id]
                        if ok {
                            if not v.addr_sink_arg(idx) {
                                if v.type.is_memory() {
                                    continue
                                }
                                {
                                    let (_, ok) = pending_uses[v.id]
                                    if ok {
                                        continue
                                    }
                                }
                                pending_uses[v.id] = NameCount { n: nc.n, count: v.uses }
                            }
                            if cs.trace > 2 {
                                fmt::fprintf(os::stderr, "=-= add indirectUE(%s) count=%d on %s\n", nc.n.sym().name, nc.count, v.long_string())
                            }
                            block_indirect_ue[v.id] = block_indirect_ue[v.id].appending(nc.n)
                            nc.count -= 1
                            if nc.count == 0 {
                                if cs.trace > 2 {
                                    fmt::fprintf(os::stderr, "=-= last use of v%d\n", arg.id)
                                }
                                pending_uses.remove(arg.id)
                            } else {
                                pending_uses[arg.id] = nc
                            }
                        }
                    }
                }
            }
            evicted.clear()
            if pending_uses.length() != 0 {
                for (id, nc) in pending_uses {
                    if cs.trace > 2 {
                        fmt::fprintf(os::stderr, "=-= evicting %q due to pendingUse %d count %d\n", nc.n.sym().name, id, nc.count)
                    }
                    rawcands.remove(nc.n)
                    evicted[nc.n] = true
                }
            }
            for (id, sl) in block_indirect_ue {
                for n in sl {
                    if evicted[n] {
                        continue
                    }
                    indirect_ue[id] = indirect_ue[id].appending(n)
                    if cs.trace > 2 {
                        fmt::fprintf(os::stderr, "=-= add final indUE v%d name %s\n", id, n.sym().name)
                    }
                }
            }
            k += 1
        }
    }
    if rawcands.length() < 2 {
        return (nil, nil)
    }
    cs.indirect_ue = indirect_ue
    if cs.trace > 2 {
        fmt::fprintf(os::stderr, "=-= iuetab:\n")
        let mutable ids = ([ssa::ID])::with_capacity(indirect_ue.length())
        for k in indirect_ue.keys() {
            ids = ids.appending(k)
        }
        slices::sort(ids)
        for id in ids {
            fmt::fprintf(os::stderr, "  v%d:", id)
            for n in indirect_ue[id] {
                fmt::fprintf(os::stderr, " %s", n.sym().name)
            }
            fmt::fprintf(os::stderr, "\n")
        }
    }
    let mutable pruned = cands[..<0]
    for k in rawcands.keys() {
        pruned = pruned.appending(k)
    }
    sort::slice(pruned, function(i: integer, j: integer) -> boolean {
        return name_less(pruned[i], pruned[j])
    })
    let mutable regions: [CandRegion] = nil
    (pruned, regions) = cs.gen_regions(pruned)
    if pruned.length() < 2 {
        return (nil, nil)
    }
    return (pruned, regions)
}

struct NameCount {
    n: &ir::Name,
    count: int32,
}

// name_less compares ci with cj to see if ci should be less than cj in
// a relative ordering of candidate variables. This is used to sort
// vars by pointerness (variables with pointers first), then in order
// of decreasing alignment, then by decreasing size. We are assuming a
// merging algorithm that merges later entries in the list into
// earlier entries. An example ordered candidate list produced by
// nameLess:
// idx   name    type       align    size
// 0:    abc     [10]*int   8        80
// 1:    xyz     [9]*int    8        72
// 2:    qrs     [2]*int    8        16
// 3:    tuv     [9]int     8        72
// 4:    wxy     [9]int32   4        36
// 5:    jkl     [8]int32   4        32
function name_less(mutable ci: &ir::Name, mutable cj: &ir::Name) -> boolean {
    if ci.mini_expr.type().has_pointers() != cj.mini_expr.type().has_pointers() {
        return ci.mini_expr.type().has_pointers()
    }
    if ci.mini_expr.type().alignment() != cj.mini_expr.type().alignment() {
        return cj.mini_expr.type().alignment() < ci.mini_expr.type().alignment()
    }
    if ci.mini_expr.type().size() != cj.mini_expr.type().size() {
        return cj.mini_expr.type().size() < ci.mini_expr.type().size()
    }
    if ci.sym().name != cj.sym().name {
        return ci.sym().name < cj.sym().name
    }
    return fmt::sprintf("%v", ci.mini_expr.mini_node.pos()) < fmt::sprintf("%v", cj.mini_expr.mini_node.pos())
}

// next_region starts at location idx and walks forward in the cands
// slice looking for variables that are "compatible" (potentially
// overlappable, in the sense that they could potentially share the
// stack slot of cands[idx]); it returns the end of the new region
// (range of compatible variables starting at idx).
function next_region(cands: [&ir::Name], idx: integer) -> integer {
    let n = cands.length()
    if idx >= n {
        return -1
    }
    let mutable c0 = cands[idx]
    let mutable szprev = c0.mini_expr.type().size()
    let mutable alnprev = c0.mini_expr.type().alignment()
    {
        let mutable j = idx + 1
        while j < n {
            let mutable cj = cands[j]
            let szj = cj.mini_expr.type().size()
            if szj > szprev {
                return j - 1
            }
            let alnj = cj.mini_expr.type().alignment()
            if alnj > alnprev {
                return j - 1
            }
            szprev = szj
            alnprev = alnj
            j += 1
        }
    }
    return n - 1
}

// Cstate.merge_visit_region tries to perform overlapping of variables with a
// given subrange of cands described by st and en (indices into our
// candidate var list), where the variables within this range have
// already been determined to be compatible with respect to type,
// size, etc. Overlapping is done in a greedy fashion: we select the
// first element in the st->en range, then walk the rest of the
// elements adding in vars whose lifetimes don't overlap with the
// first element, then repeat the process until we run out of work.
// Ordering of the candidates within the region [st,en] is important;
// within the list the assumption is that if we overlap two variables
// X and Y where X precedes Y in the list, we need to make X the
// "leader" (keep X's slot and set Y's frame offset to X's) as opposed
// to the other way around, since it's possible that Y is smaller in
// size than X.
function (cs: &Cstate).merge_visit_region(mutable mls: &MergeLocalsState, st: integer, en: integer) {
    if cs.trace > 1 {
        fmt::fprintf(os::stderr, "=-= mergeVisitRegion(st=%d, en=%d)\n", st, en)
    }
    let n = en - st + 1
    let used = bitvec::new(n as int32)
    let nxt = function(slot: integer) -> integer {
        {
            let mutable c = slot - st
            while c < n {
                if used.get(c as int32) {
                    c += 1
                    continue
                }
                return c + st
                c += 1
            }
        }
        return -1
    }
    let mutable navail = n
    let cands = cs.cands
    let mutable ivs = cs.ivs
    if cs.trace > 1 {
        fmt::fprintf(os::stderr, "  =-= navail = %d\n", navail)
    }
    while navail >= 2 {
        let leader = nxt(st)
        used.set((leader - st) as int32)
        navail -= 1
        if cs.trace > 1 {
            fmt::fprintf(os::stderr, "  =-= begin leader %d used=%s\n", leader, used.string())
        }
        let mutable elems = [leader]
        let mutable lints = ivs[leader]
        {
            let mutable succ = nxt(leader + 1)
            while succ != -1 {
                if cs.hash_deselected != nil and cs.hash_deselected[cands[succ]] {
                    succ = nxt(succ + 1)
                    continue
                }
                if used.get((succ - st) as int32) {
                    succ = nxt(succ + 1)
                    continue
                }
                if cs.trace > 1 {
                    fmt::fprintf(os::stderr, "  =-= overlap of %d[%v] {%s} with %d[%v] {%s} is: %v\n", leader, cands[leader], lints.string(), succ, cands[succ], ivs[succ].string(), lints.overlaps(ivs[succ]))
                }
                if lints.overlaps(ivs[succ]) {
                    succ = nxt(succ + 1)
                    continue
                } else {
                    elems = elems.appending(succ)
                    lints = lints.merge(ivs[succ])
                }
                succ = nxt(succ + 1)
            }
        }
        if elems.length() > 1 {
            let off = mls.vars.length()
            let mutable sl = ([integer])::with_length(elems.length())
            for (i, candslot) in elems {
                sl[i] = off + i
                mls.vars = mls.vars.appending(cands[candslot])
                mls.partition[cands[candslot]] = sl
            }
            navail -= elems.length() - 1
            for i in 0..<elems.length() {
                used.set((elems[i] - st) as int32)
            }
            if cs.trace > 1 {
                fmt::fprintf(os::stderr, "=-= overlapping %+v:\n", sl)
                for i in 0..<sl.length() {
                    dump_cand(mls.vars[sl[i]], sl[i])
                }
                for (i, v) in elems {
                    fmt::fprintf(os::stderr, "=-= %d: sl=%d %s\n", i, v, ivs[v])
                }
            }
        }
    }
}

// Cstate.perform_merging carries out variable merging within each of the
// candidate ranges in regions, returning a state object
// that describes the variable overlaps.
function (mutable cs: &Cstate).perform_merging() -> &MergeLocalsState {
    let cands = cs.cands
    let mls = &MergeLocalsState { partition: ({&ir::Name: [integer]})::new() }
    if cs.trace > 1 {
        fmt::fprintf(os::stderr, "=-= cands live before overlap:\n")
        for i in 0..<cands.length() {
            let mutable c = cands[i]
            fmt::fprintf(os::stderr, "%d: %v sz=%d ivs=%s\n", i, c.sym().name, c.mini_expr.type().size(), cs.ivs[i].string())
        }
        fmt::fprintf(os::stderr, "=-= regions (%d): ", cs.regions.length())
        for cr in cs.regions {
            fmt::fprintf(os::stderr, " [%d,%d]", cr.st, cr.en)
        }
        fmt::fprintf(os::stderr, "\n")
    }
    for cr in cs.regions {
        cs.merge_visit_region(mls, cr.st, cr.en)
    }
    if mls.vars.length() == 0 {
        return nil
    }
    return mls
}

// Cstate.compute_intervals performs a backwards sweep over the instructions
// of the function we're compiling, building up an Intervals object
// for each candidate variable by looking for upwards exposed uses
// and kills.
function (mutable cs: &Cstate).compute_intervals() {
    let mutable lv = cs.lv
    let mutable ibuilders = ([IntervalsBuilder])::with_length(cs.cands.length())
    let nvars = lv.vars.length() as int32
    let liveout = bitvec::new(nvars)
    cs.dump_func_if_selected()
    let mutable ninstr = 0
    for b in lv.f.blocks {
        ninstr += b.values.length()
    }
    let mutable iidx = ninstr - 1
    {
        let mutable k = lv.f.blocks.length() - 1
        while k >= 0 {
            let b = lv.f.blocks[k]
            let be = lv.block_effects(b)
            if cs.trace > 2 {
                fmt::fprintf(os::stderr, "=-= liveout from tail of b%d: ", k)
                for j in 0..<lv.vars.length() {
                    if be.liveout.get(j as int32) {
                        fmt::fprintf(os::stderr, " %q", lv.vars[j].sym().name)
                    }
                }
                fmt::fprintf(os::stderr, "\n")
            }
            for j in 0..<lv.vars.length() {
                let is_live = liveout.get(j as int32)
                let block_live_out = be.liveout.get(j as int32)
                if is_live {
                    if not block_live_out {
                        if cs.trace > 2 {
                            fmt::fprintf(os::stderr, "=+= at instr %d block boundary kill of %v\n", iidx, lv.vars[j])
                        }
                        ibuilders[j].kill(iidx)
                    }
                } else if block_live_out {
                    if cs.trace > 2 {
                        fmt::fprintf(os::stderr, "=+= at block-end instr %d %v becomes live\n", iidx, lv.vars[j])
                    }
                    ibuilders[j].live(iidx)
                }
            }
            liveout.copy(be.liveout)
            {
                let mutable i = b.values.length() - 1
                while i >= 0 {
                    let mutable v = b.values[i]
                    if cs.trace > 2 {
                        fmt::fprintf(os::stderr, "=-= b%d instr %d: %s\n", k, iidx, v.long_string())
                    }
                    let (pos, e) = lv.value_effects(v)
                    let becomeslive = e & UEVAR != 0
                    let iskilled = e & VARKILL != 0
                    if becomeslive and iskilled {
                        panic("should never happen")
                    }
                    if iskilled and liveout.get(pos) {
                        ibuilders[pos].kill(iidx)
                        liveout.unset(pos)
                        if cs.trace > 2 {
                            fmt::fprintf(os::stderr, "=+= at instr %d kill of %v\n", iidx, lv.vars[pos])
                        }
                    } else if becomeslive and not liveout.get(pos) {
                        ibuilders[pos].live(iidx)
                        liveout.set(pos)
                        if cs.trace > 2 {
                            fmt::fprintf(os::stderr, "=+= at instr %d upwards-exposed use of %v\n", iidx, lv.vars[pos])
                        }
                    }
                    if cs.indirect_ue != nil {
                        let ues = cs.indirect_ue[v.id]
                        for n in ues {
                            {
                                let (pos, ok) = lv.idx[n]
                                if ok {
                                    if not liveout.get(pos) {
                                        ibuilders[pos].live(iidx)
                                        liveout.set(pos)
                                        if cs.trace > 2 {
                                            fmt::fprintf(os::stderr, "=+= at instr %d v%d indirect upwards-exposed use of %v\n", iidx, v.id, lv.vars[pos])
                                        }
                                    }
                                }
                            }
                        }
                    }
                    iidx -= 1
                    i -= 1
                }
            }
            // This check disabled for now due to the way scheduling works
            // for ops that materialize values of local variables. For
            // many architecture we have rewrite rules of this form:
            // (LocalAddr <t> {sym} base mem) && t.Elem().HasPointers() => (MOVDaddr {sym} (SPanchored base mem))
            // (LocalAddr <t> {sym} base _)  && !t.Elem().HasPointers() => (MOVDaddr {sym} base)
            // which are designed to ensure that if you have a pointerful
            // variable "abc" sequence
            // v30 = VarDef <mem> {abc} v21
            // v31 = LocalAddr <*SB> {abc} v2 v30
            // v32 = Zero <mem> {SB} [2056] v31 v30
            // this will be lowered into
            // v30 = VarDef <mem> {sb} v21
            // v106 = SPanchored <uintptr> v2 v30
            // v31 = MOVDaddr <*SB> {sb} v106
            // v3 = DUFFZERO <mem> [2056] v31 v30
            // Note the SPanchored: this ensures that the scheduler won't
            // move the MOVDaddr earlier than the vardef. With a variable
            // "xyz" that has no pointers, however, if we start with
            // v66 = VarDef <mem> {t2} v65
            // v67 = LocalAddr <*T> {t2} v2 v66
            // v68 = Zero <mem> {T} [2056] v67 v66
            // we might lower to
            // v66 = VarDef <mem> {t2} v65
            // v29 = MOVDaddr <*T> {t2} [2032] v2
            // v43 = LoweredZero <mem> v67 v29 v66
            // v68 = Zero [2056] v2 v43
            // where that MOVDaddr can float around arbitrarily, meaning
            // that we may see an upwards-exposed use to it before the
            // VarDef.
            // One avenue to restoring the check below would be to change
            // the rewrite rules to something like
            // (LocalAddr <t> {sym} base mem) && (t.Elem().HasPointers() || isMergeCandidate(t) => (MOVDaddr {sym} (SPanchored base mem))
            // however that change will have to be carefully evaluated,
            // since it would constrain the scheduler for _all_ LocalAddr
            // ops for potential merge candidates, even if we don't
            // actually succeed in any overlaps. This will be revisitged in
            // a later CL if possible.
            const CHECK_LIVE_ON_ENTRY = false
            if CHECK_LIVE_ON_ENTRY and b == lv.f.entry {
                for (j, v) in lv.vars {
                    if liveout.get(j as int32) {
                        lv.f.fatalf("%v %L recorded as live on entry", lv.fn.nname, v)
                    }
                }
            }
            k -= 1
        }
    }
    if iidx != -1 {
        panic("iidx underflow")
    }
    let mutable ivs = ([Intervals])::with_length(cs.cands.length())
    for i in 0..<cs.cands.length() {
        let mutable err: Error = nil
        (ivs[i], err) = ibuilders[i].finish()
        if err != nil {
            cs.dump_func()
            base::fatalf_at(cs.cands[i].mini_expr.mini_node.pos(), "interval construct error for var %q in func %q (%d instrs): %v", cs.cands[i].sym().name, ir::func_name(cs.fn), ninstr, err)
        }
    }
    cs.ivs = ivs
}

function fmt_full_pos(p: src::XPos) -> string {
    let mutable sb = strings::Builder {}
    let mutable sep = ""
    base::ctxt.all_pos(p, function(pos: src::Pos) {
        sb.write_string(sep)
        sep = "|"
        let file = filepath::base(pos.filename())
        fmt::fprintf(&sb, "%s:%d:%d", file, pos.lico.line(), pos.lico.col())
    })
    return sb.string()
}

function dump_cand(mutable c: &ir::Name, i: integer) {
    fmt::fprintf(os::stderr, " %d: %s %q sz=%d hp=%v align=%d t=%v\n", i, fmt_full_pos(c.mini_expr.mini_node.pos()), c.sym().name, c.mini_expr.type().size(), c.mini_expr.type().has_pointers(), c.mini_expr.type().alignment(), c.mini_expr.type())
}

// for unit testing only.
export function make_merge_locals_state(partition: {&ir::Name: [integer]}, vars: [&ir::Name]) -> (&MergeLocalsState, Error) {
    let mutable mls = &MergeLocalsState { partition: partition, vars: vars }
    {
        let err = mls.check()
        if err != nil {
            return (nil, err)
        }
    }
    return (mls, nil)
}
