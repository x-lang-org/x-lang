// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/internal/modload/edit.go
module modload

import context
import errors
import fmt
import maps
import os
import slices
import cmd.go.internal.cfg
import cmd.go.internal.gover
import cmd.go.internal.mvs
import cmd.internal.par
import "golang.org/x/mod/module" as module_val

// edit_requirements returns an edited version of rs such that:
// 1. Each module version in mustSelect is selected.
// 2. Each module version in tryUpgrade is upgraded toward the indicated
// version as far as can be done without violating (1).
// (Other upgrades are also allowed if they are caused by
// transitive requirements of versions in mustSelect or
// tryUpgrade.)
// 3. Each module version in rs.rootModules (or rs.graph, if rs is unpruned)
// is downgraded or upgraded from its original version only to the extent
// needed to satisfy (1) and (2).
// Generally, the module versions in mustSelect are due to the module or a
// package within the module matching an explicit command line argument to 'go
// get', and the versions in tryUpgrade are transitive dependencies that are
// either being upgraded by 'go get -u' or being added to satisfy some
// otherwise-missing package import.
// If pruning is enabled, the roots of the edited requirements include an
// explicit entry for each module path in tryUpgrade, mustSelect, and the roots
// of rs, unless the selected version for the module path is "none".
function edit_requirements(mutable ld: &Loader, ctx: context::Context, mutable rs: &Requirements, try_upgrade: [module_val::Version], must_select: [module_val::Version]) -> (&Requirements, boolean, Error) {
    let mutable edited: &Requirements = nil
    let mutable changed: boolean = false
    let mutable err: Error = nil
    if rs.pruning == WORKSPACE {
        panic("editRequirements cannot edit workspace requirements")
    }
    let mutable orig = rs
    let mutable root_pruning = orig.pruning
    for m in must_select {
        if m.path == "go" {
            root_pruning = pruning_for_go_version(m.version)
            break
        } else if m.path == "toolchain" and pruning_for_go_version(gover::from_toolchain(m.version)) == UNPRUNED {
            root_pruning = UNPRUNED
            break
        }
    }
    if root_pruning != rs.pruning {
        (rs, err) = convert_pruning(ld, ctx, rs, root_pruning)
        if err != nil {
            return (orig, false, err)
        }
    }
    let mutable selected_root: {string: string} = nil
    if root_pruning == PRUNED {
        selected_root = maps::clone(rs.max_root_version)
    } else {
        let (mutable mg, err) = rs.graph(ld, ctx)
        if err != nil {
            return (orig, false, err)
        }
        let bl = mg.build_list()[ld.main_modules.len()..]
        selected_root = ({string: string})::with_capacity(bl.length())
        for m in bl {
            selected_root[m.path] = m.version
        }
    }
    for r in try_upgrade {
        {
            let (v, ok) = selected_root[r.path]
            if ok and gover::mod_compare(r.path, v, r.version) >= 0 {
                continue
            }
        }
        if cfg::build_v {
            fmt::fprintf(os::stderr, "go: trying upgrade to %v\n", r)
        }
        selected_root[r.path] = r.version
    }
    let mutable conflicts: [Conflict] = nil
    let mutable must_select_version = ({string: string})::with_capacity(must_select.length())
    for r in must_select {
        {
            let (v, ok) = must_select_version[r.path]
            if ok and v != r.version {
                let prev = module_val::Version { path: r.path, version: v }
                if gover::mod_compare(r.path, v, r.version) > 0 {
                    conflicts = conflicts.appending(Conflict { path: [prev], constraint: r })
                } else {
                    conflicts = conflicts.appending(Conflict { path: [r], constraint: prev })
                }
                continue
            }
        }
        must_select_version[r.path] = r.version
        selected_root[r.path] = r.version
    }
    let mutable roots: [module_val::Version] = nil
    let mutable roots_dirty = true
    let mutable rejected_root = ({module_val::Version: boolean})::new()
    while roots_dirty and conflicts.length() == 0 {
        roots = roots[..<0]
        for (p, v) in selected_root {
            if v != "none" {
                roots = roots.appending(module_val::Version { path: p, version: v })
            }
        }
        gover::mod_sort(roots)
        let (mutable mg, upgraded_roots, err) = extend_graph(ld, ctx, root_pruning, roots, selected_root)
        if err != nil {
            if mg == nil {
                return (orig, false, err)
            }
            {
                let (_, ok) = errors::as_type<&gover::TooNewError>(err)
                if ok {
                    return (orig, false, err)
                }
            }
        }
        let mutable extended_root_pruning = ({module_val::Version: ModPruning})::with_capacity(roots.length() + upgraded_roots.length())
        let find_pruning = function(m: module_val::Version) -> ModPruning {
            if root_pruning == PRUNED {
                let (summary, _) = mg.load_cache.get(m)
                if summary != nil and summary.pruning == UNPRUNED {
                    return UNPRUNED
                }
            }
            return root_pruning
        }
        for m in roots {
            extended_root_pruning[m] = find_pruning(m)
        }
        for m in upgraded_roots.keys() {
            extended_root_pruning[m] = find_pruning(m)
        }
        let mutable t = DqTracker { extended_root_pruning: extended_root_pruning }
        mg.g.walk_breadth_first(function(m: module_val::Version) {
            {
                let (max, ok) = must_select_version[m.path]
                if ok and gover::mod_compare(m.path, m.version, max) > 0 {
                    t.disqualify(m, PRUNED, DqState { dep: m })
                    return
                }
            }
            let (summary, err) = mg.load_cache.get(m)
            if err != nil and err != par::err_cache_entry_not_found {
                t.disqualify(m, PRUNED, DqState { err: err })
                return
            }
            let (reqs, ok) = mg.required_by(m)
            if not ok {
                return
            }
            if summary == nil {
                if m.version != "" {
                    panic(fmt::sprintf("internal error: %d reqs present for %v, but summary is nil", reqs.length(), m))
                }
                return
            }
            for r in reqs {
                {
                    let (max, ok) = must_select_version[r.path]
                    if ok and gover::mod_compare(r.path, r.version, max) > 0 {
                        t.disqualify(m, PRUNED, DqState { dep: r })
                        return
                    }
                }
            }
            for r in reqs {
                if not t.require(m, r) {
                    break
                }
            }
        })
        roots_dirty = false
        for m in roots {
            let (path, mutable err) = t.path(m, extended_root_pruning[m])
            if path.length() == 0 and err == nil {
                continue
            }
            let mutable conflict = Conflict { path: path, err: err }
            if err == nil {
                let last: module_val::Version = path[path.length() - 1]
                let (must_v, ok) = must_select_version[last.path]
                if not ok {
                    fmt::fprintf(os::stderr, "go: %v\n", conflict)
                    panic("internal error: found a version conflict, but no constraint it violates")
                }
                conflict.constraint = module_val::Version { path: last.path, version: must_v }
            }
            {
                let (v, ok) = must_select_version[m.path]
                if ok and v == m.version {
                    conflicts = conflicts.appending(conflict)
                    continue
                }
            }
            {
                let v = mg.selected(m.path)
                if v != m.version {
                    let u = module_val::Version { path: m.path, version: v }
                    let (u_pruning, ok) = t.extended_root_pruning[m]
                    if not ok {
                        fmt::fprintf(os::stderr, "go: %v\n", conflict)
                        panic(fmt::sprintf("internal error: selected version of root %v is %v, but it was not expanded as a new root", m, u))
                    }
                    if not t.check(u, u_pruning).is_disqualified() and not rejected_root[u] {
                        continue
                    }
                }
            }
            let (mutable orig_mg, _) = orig.graph(ld, ctx)
            let orig_v = orig_mg.selected(m.path)
            if conflict.err != nil and orig_v == m.version {
                conflicts = conflicts.appending(conflict)
                continue
            }
            rejected_root[m] = true
            let mutable prev = m
            loop {
                (prev, err) = previous_version(ld, ctx, prev)
                if gover::mod_compare(m.path, m.version, orig_v) > 0 and (gover::mod_compare(m.path, prev.version, orig_v) < 0 or err != nil) {
                    prev.version = orig_v
                } else if err != nil {
                    return (orig, false, err)
                }
                if rejected_root[prev] {
                    continue
                }
                let mutable pruning = root_pruning
                if pruning == PRUNED {
                    {
                        let (summary, err) = mg.load_cache.get(m)
                        if err == nil {
                            pruning = summary.pruning
                        }
                    }
                }
                if t.check(prev, pruning).is_disqualified() {
                    rejected_root[prev] = true
                    continue
                }
                break
            }
            selected_root[m.path] = prev.version
            roots_dirty = true
            if conflict.err != nil or cfg::build_v {
                let mutable action: string = ""
                if prev.version == "none" {
                    action = fmt::sprintf("removing %s", m)
                } else if prev.version == orig_v {
                    action = fmt::sprintf("restoring %s", prev)
                } else {
                    action = fmt::sprintf("trying %s", prev)
                }
                fmt::fprintf(os::stderr, "go: %s\n\t%s\n", conflict.summary(), action)
            }
        }
        if roots_dirty {
            continue
        }
        let mutable upgraded_from: [module_val::Version] = nil
        for (p, v) in selected_root {
            {
                let (_, ok) = must_select_version[p]
                if not ok {
                    {
                        let actual = mg.selected(p)
                        if actual != v {
                            if cfg::build_v {
                                upgraded_from = upgraded_from.appending(module_val::Version { path: p, version: v })
                            }
                            selected_root[p] = actual
                            roots_dirty = true
                        }
                    }
                }
            }
        }
        if roots_dirty {
            if cfg::build_v {
                gover::mod_sort(upgraded_from)
                for m in upgraded_from {
                    fmt::fprintf(os::stderr, "go: accepting indirect upgrade from %v to %s\n", m, selected_root[m.path])
                }
            }
            continue
        }
        break
    }
    if conflicts.length() > 0 {
        return (orig, false, &ConstraintError { conflicts: conflicts })
    }
    if root_pruning == UNPRUNED {
        let mutable root_paths: [string] = nil
        for m in must_select {
            if m.version != "none" and not ld.main_modules.contains(m.path) {
                root_paths = root_paths.appending(m.path)
            }
        }
        for m in roots {
            {
                let (v, ok) = rs.root_selected(ld, m.path)
                if ok and (v == m.version or rs.direct[m.path]) {
                    root_paths = root_paths.appending(m.path)
                }
            }
        }
        (roots, err) = mvs::req(ld.main_modules.must_get_single_main_module(ld), root_paths, &MvsReqs { ld: ld, roots: roots })
        if err != nil {
            return (nil, false, err)
        }
    }
    changed = root_pruning != orig.pruning or not slices::equal(roots, orig.root_modules)
    if not changed {
        return (orig, false, nil)
    }
    let mutable direct = ({string: boolean})::with_capacity(rs.direct.length())
    for m in roots {
        if rs.direct[m.path] {
            direct[m.path] = true
        }
    }
    edited = new_requirements(ld, root_pruning, roots, direct)
    if root_pruning == UNPRUNED {
        {
            let (v, ok) = edited.root_selected(ld, "go")
            if ok and pruning_for_go_version(v) == PRUNED {
                (edited, err) = convert_pruning(ld, ctx, edited, PRUNED)
                if err != nil {
                    return (orig, false, err)
                }
            }
        }
    }
    return (edited, true, nil)
}

// extend_graph loads the module graph from roots, and iteratively extends it by
// unpruning the selected version of each module path that is a root in rs or in
// the roots slice until the graph reaches a fixed point.
// The graph is guaranteed to converge to a fixed point because unpruning a
// module version can only increase (never decrease) the selected versions,
// and the set of versions for each module is finite.
// The extended graph is useful for diagnosing version conflicts: for each
// selected module version, it can provide a complete path of requirements from
// some root to that version.
function extend_graph(ld: &Loader, ctx: context::Context, root_pruning: ModPruning, roots: [module_val::Version], selected_root: {string: string}) -> (&ModuleGraph, {module_val::Version: boolean}, Error) {
    let mutable mg: &ModuleGraph = nil
    let mutable upgraded_root: {module_val::Version: boolean} = nil
    let mutable err: Error = nil
    loop {
        (mg, err) = read_mod_graph(ld, ctx, root_pruning, roots, upgraded_root)
        if root_pruning == UNPRUNED {
            break
        }
        let n_prev_roots = upgraded_root.length()
        for p in selected_root.keys() {
            let v = mg.g.selected(p)
            if v == "none" {
                continue
            }
            let m = module_val::Version { path: p, version: v }
            {
                let (_, ok) = mg.g.required_by(m)
                if not ok and not upgraded_root[m] {
                    if upgraded_root == nil {
                        upgraded_root = ({module_val::Version: boolean})::new()
                    }
                    upgraded_root[m] = true
                }
            }
        }
        if upgraded_root.length() == n_prev_roots {
            break
        }
    }
    return (mg, upgraded_root, err)
}

struct PerPruning<T> {
    pruned: T,
    unpruned: T,
}

function (pp: PerPruning<T>).from(p: ModPruning) -> T {
    if p == UNPRUNED {
        return pp.unpruned
    }
    return pp.pruned
}

// A dqTracker tracks and propagates the reason that each module version
// cannot be included in the module graph.
struct DqTracker {
    extended_root_pruning: {module_val::Version: ModPruning},
    dq_reason: {module_val::Version: PerPruning<DqState>},
    requiring: {module_val::Version: [module_val::Version]},
}

// A dqState indicates whether and why a module version is “disqualified” from
// being used in a way that would incorporate its requirements.
// The zero dqState indicates that the module version is not known to be
// disqualified, either because it is ok or because we are currently traversing
// a cycle that includes it.
struct DqState {
    err: Error,
    dep: module_val::Version,
}

function (dq: DqState).is_disqualified() -> boolean {
    return dq != DqState {}
}

export function (dq: DqState).string() -> string {
    if dq.err != nil {
        return dq.err.error()
    }
    if dq.dep != module_val::Version {} {
        return dq.dep.string()
    }
    return "(no conflict)"
}

// DqTracker.require records that m directly requires r, in case r becomes disqualified.
// (These edges are in the opposite direction from the edges in an mvs.Graph.)
// If r is already disqualified, require propagates the disqualification to m
// and returns the reason for the disqualification.
function (mutable t: &DqTracker).require(m: module_val::Version, r: module_val::Version) -> boolean {
    let rdq = t.dq_reason[r]
    let (root_pruning, is_root) = t.extended_root_pruning[r]
    if is_root and rdq.from(root_pruning).is_disqualified() {
        t.disqualify(m, PRUNED, DqState { dep: r })
        return false
    }
    {
        let dq = rdq.from(UNPRUNED)
        if dq.is_disqualified() {
            t.disqualify(m, UNPRUNED, DqState { dep: r })
            {
                let (_, ok) = t.extended_root_pruning[m]
                if not ok {
                    return false
                }
            }
        }
    }
    if t.requiring == nil {
        t.requiring = ({module_val::Version: [module_val::Version]})::new()
    }
    t.requiring[r] = t.requiring[r].appending(m)
    return true
}

// DqTracker.disqualify records why the dependencies of m cannot be included in the module
// graph if reached from a part of the graph with the given pruning.
// Since the pruned graph is a subgraph of the unpruned graph, disqualifying a
// module from a pruned part of the graph also disqualifies it in the unpruned
// parts.
function (mutable t: &DqTracker).disqualify(m: module_val::Version, from_pruning: ModPruning, reason: DqState) {
    if not reason.is_disqualified() {
        panic("internal error: disqualify called with a non-disqualifying dqState")
    }
    let mutable dq = t.dq_reason[m]
    if dq.from(from_pruning).is_disqualified() {
        return
    }
    let (root_pruning, is_root) = t.extended_root_pruning[m]
    if from_pruning == PRUNED {
        dq.pruned = reason
        if not dq.unpruned.is_disqualified() {
            dq.unpruned = reason
        }
    } else {
        dq.unpruned = reason
        if dq.pruned.is_disqualified() {
            panic(fmt::sprintf("internal error: %v is marked as disqualified when pruned, but not when unpruned", m))
        }
        if is_root and root_pruning == UNPRUNED {
            dq.pruned = reason
        }
    }
    if t.dq_reason == nil {
        t.dq_reason = ({module_val::Version: PerPruning<DqState>})::new()
    }
    t.dq_reason[m] = dq
    if is_root and (from_pruning == PRUNED or root_pruning == UNPRUNED) {
        for p in t.requiring[m] {
            t.disqualify(p, PRUNED, DqState { dep: m })
        }
        t.requiring.remove(m)
        return
    }
    for p in t.requiring[m] {
        t.disqualify(p, UNPRUNED, DqState { dep: m })
    }
    if not is_root {
        t.requiring.remove(m)
    }
}

// DqTracker.check reports whether m is disqualified in the given pruning context.
function (t: &DqTracker).check(m: module_val::Version, pruning: ModPruning) -> DqState {
    return t.dq_reason[m].from(pruning)
}

// DqTracker.path returns the path from m to the reason it is disqualified, which may be
// either a module that violates constraints or an error in loading
// requirements.
// If m is not disqualified, path returns (nil, nil).
function (t: &DqTracker).path(mutable m: module_val::Version, mutable pruning: ModPruning) -> ([module_val::Version], Error) {
    let mutable path: [module_val::Version] = nil
    loop {
        {
            let (root_pruning, is_root) = t.extended_root_pruning[m]
            if is_root and root_pruning == UNPRUNED {
                pruning = UNPRUNED
            }
        }
        let dq = t.dq_reason[m].from(pruning)
        if not dq.is_disqualified() {
            return (path, nil)
        }
        path = path.appending(m)
        if dq.err != nil or dq.dep == m {
            return (path, dq.err)
        }
        m = dq.dep
    }
}
