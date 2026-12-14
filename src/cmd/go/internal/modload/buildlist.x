// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/internal/modload/buildlist.go
module modload

import context
import errors
import fmt
import maps
import os
import runtime
import runtime.debug
import slices
import strings
import sync
import sync.atomic
import cmd.go.internal.base
import cmd.go.internal.cfg
import cmd.go.internal.gover
import cmd.go.internal.mvs
import cmd.internal.par
import "golang.org/x/mod/module" as module_val

// A Requirements represents a logically-immutable set of root module requirements.
export struct Requirements {
    pruning: ModPruning,
    root_modules: [module_val::Version],
    max_root_version: {string: string},
    direct: {string: boolean},
    graph_once: sync::Once,
    graph_field: atomic::Pointer<CachedGraph>,
}

// A cachedGraph is a non-nil *ModuleGraph, together with any error discovered
// while loading that graph.
struct CachedGraph {
    mg: &ModuleGraph,
    err: Error,
}

function must_have_go_root(roots: [module_val::Version]) {
    for m in roots {
        if m.path == "go" {
            return
        }
    }
    panic("go: internal error: missing go root module")
}

// new_requirements returns a new requirement set with the given root modules.
// The dependencies of the roots will be loaded lazily at the first call to the
// Graph method.
// The rootModules slice must be sorted according to gover.ModSort.
// The caller must not modify the rootModules slice or direct map after passing
// them to newRequirements.
// If vendoring is in effect, the caller must invoke initVendor on the returned
// *Requirements before any other method.
function new_requirements(mutable ld: &Loader, pruning: ModPruning, root_modules: [module_val::Version], direct: {string: boolean}) -> &Requirements {
    must_have_go_root(root_modules)
    if pruning != WORKSPACE {
        if ld.work_file_path != "" {
            panic("in workspace mode, but pruning is not workspace in newRequirements")
        }
    }
    if pruning != WORKSPACE {
        if ld.work_file_path != "" {
            panic("in workspace mode, but pruning is not workspace in newRequirements")
        }
        for (i, m) in root_modules {
            if m.version == "" and ld.main_modules.contains(m.path) {
                panic(fmt::sprintf("newRequirements called with untrimmed build list: rootModules[%v] is a main module", i))
            }
            if m.path == "" or m.version == "" {
                panic(fmt::sprintf("bad requirement: rootModules[%v] = %v", i, m))
            }
        }
    }
    let mutable rs = &Requirements {
        pruning: pruning,
        root_modules: root_modules,
        max_root_version: ({string: string})::with_capacity(root_modules.length()),
        direct: direct,
    }
    for (i, m) in root_modules {
        if i > 0 {
            let prev = root_modules[i - 1]
            if prev.path > m.path or (prev.path == m.path and gover::mod_compare(m.path, prev.version, m.version) > 0) {
                panic(fmt::sprintf("newRequirements called with unsorted roots: %v", root_modules))
            }
        }
        {
            let (v, ok) = rs.max_root_version[m.path]
            if ok and gover::mod_compare(m.path, v, m.version) >= 0 {
                continue
            }
        }
        rs.max_root_version[m.path] = m.version
    }
    if rs.max_root_version["go"] == "" {
        panic("newRequirements called without a \"go\" version")
    }
    return rs
}

// Requirements.string returns a string describing the Requirements for debugging.
export function (rs: &Requirements).string() -> string {
    return fmt::sprintf("{%v %v}", rs.pruning, rs.root_modules)
}

// Requirements.init_vendor initializes rs.graph from the given list of vendored module
// dependencies, overriding the graph that would normally be loaded from module
// requirements.
function (mutable rs: &Requirements).init_vendor(mutable ld: &Loader, vendor_list: [module_val::Version]) {
    rs.graph_once.do(function() {
        let mutable roots = ld.main_modules.versions()
        if ld.in_workspace_mode() {
            roots = rs.root_modules
        }
        let mutable mg = &ModuleGraph { g: mvs::new_graph(cmp_version, roots) }
        if rs.pruning == PRUNED {
            let main_module = ld.main_modules.must_get_single_main_module(ld)
            let mutable inconsistent = false
            for m in vendor_list {
                {
                    let (v, ok) = rs.root_selected(ld, m.path)
                    if not ok or v != m.version {
                        base::errorf("go: vendored module %v should be required explicitly in go.mod", m)
                        inconsistent = true
                    }
                }
            }
            if inconsistent {
                base::fatal(err_go_mod_dirty)
            }
            mg.g.require(main_module, rs.root_modules)
        } else {
            let vendor_mod = module_val::Version { path: "vendor/modules.txt", version: "" }
            if ld.in_workspace_mode() {
                for m in ld.main_modules.versions() {
                    let (reqs, _) = roots_from_mod_file(ld, m, ld.main_modules.mod_file(m), OMIT_TOOLCHAIN_ROOT)
                    mg.g.require(m, reqs.appending(vendor_mod))
                }
                mg.g.require(vendor_mod, vendor_list)
            } else {
                let main_module = ld.main_modules.must_get_single_main_module(ld)
                mg.g.require(main_module, rs.root_modules.appending(vendor_mod))
                mg.g.require(vendor_mod, vendor_list)
            }
        }
        rs.graph_field.store(&CachedGraph { mg: mg, err: nil })
    })
}

// Requirements.go_version returns the Go language version for the Requirements.
export function (mutable rs: &Requirements).go_version(ld: &Loader) -> string {
    let (v, _) = rs.root_selected(ld, "go")
    if v == "" {
        panic("internal error: missing go version in modload.Requirements")
    }
    return v
}

// Requirements.root_selected returns the version of the root dependency with the given module
// path, or the zero module.Version and ok=false if the module is not a root
// dependency.
function (rs: &Requirements).root_selected(mutable ld: &Loader, path: string) -> (string, boolean) {
    if ld.main_modules.contains(path) {
        return ("", true)
    }
    {
        let (v, ok) = rs.max_root_version[path]
        if ok {
            return (v, true)
        }
    }
    return ("", false)
}

// Requirements.has_redundant_root returns true if the root list contains multiple requirements
// of the same module or a requirement on any version of the main module.
// Redundant requirements should be pruned, but they may influence version
// selection.
function (rs: &Requirements).has_redundant_root(mutable ld: &Loader) -> boolean {
    for (i, m) in rs.root_modules {
        if ld.main_modules.contains(m.path) or (i > 0 and m.path == rs.root_modules[i - 1].path) {
            return true
        }
    }
    return false
}

// Requirements.graph returns the graph of module requirements loaded from the current
// root modules (as reported by RootModules).
// Graph always makes a best effort to load the requirement graph despite any
// errors, and always returns a non-nil *ModuleGraph.
// If the requirements of any relevant module fail to load, Graph also
// returns a non-nil error of type *mvs.BuildListError.
export function (mutable rs: &Requirements).graph(ld: &Loader, ctx: context::Context) -> (&ModuleGraph, Error) {
    rs.graph_once.do(function() {
        let (mg, mg_err) = read_mod_graph(ld, ctx, rs.pruning, rs.root_modules, nil)
        rs.graph_field.store(&CachedGraph { mg: mg, err: mg_err })
    })
    let cached = rs.graph_field.load()
    return (cached.mg, cached.err)
}

// Requirements.is_direct returns whether the given module provides a package directly
// imported by a package or test in the main module.
export function (rs: &Requirements).is_direct(path: string) -> boolean {
    return rs.direct[path]
}

// A ModuleGraph represents the complete graph of module dependencies
// of a main module.
// If the main module supports module graph pruning, the graph does not include
// transitive dependencies of non-root (implicit) dependencies.
export struct ModuleGraph {
    g: &mvs::Graph,
    load_cache: par::ErrCache<module_val::Version, &ModFileSummary>,
    build_list_once: sync::Once,
    build_list_field: [module_val::Version],
    check_paths_once: sync::Once,
}

let mutable read_mod_graph_debug_once = sync::Once {}

// read_mod_graph reads and returns the module dependency graph starting at the
// given roots.
// The requirements of the module versions found in the unprune map are included
// in the graph even if they would normally be pruned out.
// Unlike LoadModGraph, readModGraph does not attempt to diagnose or update
// inconsistent roots.
function read_mod_graph(mutable ld: &Loader, ctx: context::Context, pruning: ModPruning, roots: [module_val::Version], unprune: {module_val::Version: boolean}) -> (&ModuleGraph, Error) {
    must_have_go_root(roots)
    if pruning == PRUNED {
        read_mod_graph_debug_once.do(function() {
            for f in strings::split_seq(os::getenv("GODEBUG"), ",") {
                when f is {
                    "lazymod=log" => {
                        debug::print_stack()
                        fmt::fprintf(os::stderr, "go: read full module graph.\n")
                    }
                    "lazymod=strict" => {
                        debug::print_stack()
                        base::fatalf("go: read full module graph (forbidden by GODEBUG=lazymod=strict).")
                    }
                }
            }
        })
    }
    let mutable graph_roots: [module_val::Version] = nil
    if ld.in_workspace_mode() {
        graph_roots = roots
    } else {
        graph_roots = ld.main_modules.versions()
    }
    let mutable mu = sync::Mutex {}
    let mutable has_error: boolean = false
    let mutable mg = &ModuleGraph { g: mvs::new_graph(cmp_version, graph_roots) }
    if pruning != WORKSPACE {
        if ld.in_workspace_mode() {
            panic("pruning is not workspace in workspace mode")
        }
        mg.g.require(ld.main_modules.must_get_single_main_module(ld), roots)
    }
    struct DedupKey {
        m: module_val::Version,
        pruning: ModPruning,
    }
    let mutable load_queue = par::new_queue(runtime::gomaxprocs(0))
    let mutable loading = sync::Map {}
    let load_one = function(m: module_val::Version) -> (&ModFileSummary, Error) {
        return mg.load_cache.do(m, function() -> (&ModFileSummary, Error) {
            let (summary, err) = go_mod_summary(ld, m)
            mu.lock()
            if err == nil {
                mg.g.require(m, summary.require)
            } else {
                has_error = true
            }
            mu.unlock()
            return (summary, err)
        })
    }
    let mutable enqueue: (module_val::Version, ModPruning) -> unit = nil
    enqueue = function(m: module_val::Version, pruning: ModPruning) {
        if m.version == "none" {
            return
        }
        {
            let (_, dup) = loading.load_or_store(DedupKey { m: m, pruning: pruning }, nil)
            if dup {
                return
            }
        }
        load_queue.add(function() {
            let (summary, err) = load_one(m)
            if err != nil {
                return
            }
            let mutable next_pruning = summary.pruning
            if pruning == UNPRUNED {
                next_pruning = UNPRUNED
            }
            for r in summary.require {
                if pruning != PRUNED or summary.pruning == UNPRUNED or unprune[r] {
                    enqueue(r, next_pruning)
                }
            }
        })
    }
    must_have_go_root(roots)
    for m in roots {
        enqueue(m, pruning)
    }
    load_queue.idle().receive()
    if pruning == WORKSPACE {
        let mutable has_deps_in_all = ({string: boolean})::new()
        let mutable seen = ({module_val::Version: boolean})::new()
        for m in roots {
            has_deps_in_all[m.path] = true
        }
        loop {
            let mutable needs_enqueueing = ({module_val::Version: boolean})::new()
            for p in has_deps_in_all.keys() {
                let m = module_val::Version { path: p, version: mg.g.selected(p) }
                if not seen[m] {
                    needs_enqueueing[m] = true
                    continue
                }
                let (reqs, _) = mg.g.required_by(m)
                for r in reqs {
                    let s = module_val::Version { path: r.path, version: mg.g.selected(r.path) }
                    if gover::mod_compare(r.path, s.version, r.version) > 0 and not seen[s] {
                        needs_enqueueing[s] = true
                    }
                }
            }
            if needs_enqueueing.length() == 0 {
                break
            }
            for p in needs_enqueueing.keys() {
                enqueue(p, WORKSPACE)
                seen[p] = true
                has_deps_in_all[p.path] = true
            }
            load_queue.idle().receive()
        }
    }
    if has_error {
        return (mg, mg.find_error())
    }
    return (mg, nil)
}

// ModuleGraph.required_by returns the dependencies required by module m in the graph,
// or ok=false if module m's dependencies are pruned out.
// The caller must not modify the returned slice, but may safely append to it
// and may rely on it not to be modified.
export function (mutable mg: &ModuleGraph).required_by(m: module_val::Version) -> ([module_val::Version], boolean) {
    return mg.g.required_by(m)
}

// ModuleGraph.selected returns the selected version of the module with the given path.
// If no version is selected, Selected returns version "none".
export function (mutable mg: &ModuleGraph).selected(path: string) -> string {
    return mg.g.selected(path)
}

// ModuleGraph.walk_breadth_first invokes f once, in breadth-first order, for each module
// version other than "none" that appears in the graph, regardless of whether
// that version is selected.
export function (mutable mg: &ModuleGraph).walk_breadth_first(f: (module_val::Version) -> unit) {
    mg.g.walk_breadth_first(f)
}

// ModuleGraph.build_list returns the selected versions of all modules present in the graph,
// beginning with the main modules.
// The order of the remaining elements in the list is deterministic
// but arbitrary.
// The caller must not modify the returned list, but may safely append to it
// and may rely on it not to be modified.
export function (mutable mg: &ModuleGraph).build_list() -> [module_val::Version] {
    mg.build_list_once.do(function() {
        mg.build_list_field = slices::clip(mg.g.build_list())
    })
    return mg.build_list_field
}

function (mutable mg: &ModuleGraph).find_error() -> Error {
    let err_stack = mg.g.find_path(function(m: module_val::Version) -> boolean {
        let (_, err) = mg.load_cache.get(m)
        return err != nil and err != par::err_cache_entry_not_found
    })
    if err_stack.length() > 0 {
        let (_, err) = mg.load_cache.get(err_stack[err_stack.length() - 1])
        let no_upgrade: (module_val::Version, module_val::Version) -> boolean = nil
        return mvs::new_build_list_error(err, err_stack, no_upgrade)
    }
    return nil
}

function (mutable mg: &ModuleGraph).all_roots_selected(mutable ld: &Loader) -> boolean {
    let mutable roots: [module_val::Version] = nil
    if ld.in_workspace_mode() {
        roots = ld.main_modules.versions()
    } else {
        (roots, _) = mg.g.required_by(ld.main_modules.must_get_single_main_module(ld))
    }
    for m in roots {
        if mg.selected(m.path) != m.version {
            return false
        }
    }
    return true
}

// load_mod_graph loads and returns the graph of module dependencies of the main module,
// without loading any packages.
// If the goVersion string is non-empty, the returned graph is the graph
// as interpreted by the given Go version (instead of the version indicated
// in the go.mod file).
// Modules are loaded automatically (and lazily) in LoadPackages:
// LoadModGraph need only be called if LoadPackages is not,
// typically in commands that care about modules but no particular package.
export function load_mod_graph(mutable ld: &Loader, ctx: context::Context, go_version: string) -> (&ModuleGraph, Error) {
    let (mutable rs, mutable err) = load_mod_file_inner(ld, ctx, nil)
    if err != nil {
        return (nil, err)
    }
    if go_version != "" {
        let (v, _) = rs.root_selected(ld, "go")
        if gover::compare(v, gover::GO_STRICT_VERSION) >= 0 and gover::compare(go_version, v) < 0 {
            return (nil, fmt::errorf("requested Go version %s cannot load module graph (requires Go >= %s)", go_version, v))
        }
        let pruning = pruning_for_go_version(go_version)
        if pruning == UNPRUNED and rs.pruning != UNPRUNED {
            rs = new_requirements(ld, UNPRUNED, rs.root_modules, rs.direct)
        }
        return rs.graph(ld, ctx)
    }
    let mutable mg: &ModuleGraph = nil
    (rs, mg, err) = expand_graph(ld, ctx, rs)
    if err != nil {
        return (nil, err)
    }
    ld.requirements = rs
    return (mg, nil)
}

// expand_graph loads the complete module graph from rs.
// If the complete graph reveals that some root of rs is not actually the
// selected version of its path, expandGraph computes a new set of roots that
// are consistent. (With a pruned module graph, this may result in upgrades to
// other modules due to requirements that were previously pruned out.)
// expandGraph returns the updated roots, along with the module graph loaded
// from those roots and any error encountered while loading that graph.
// expandGraph returns non-nil requirements and a non-nil graph regardless of
// errors. On error, the roots might not be updated to be consistent.
function expand_graph(ld: &Loader, ctx: context::Context, mutable rs: &Requirements) -> (&Requirements, &ModuleGraph, Error) {
    let (mutable mg, mutable mg_err) = rs.graph(ld, ctx)
    if mg_err != nil {
        return (rs, mg, mg_err)
    }
    if not mg.all_roots_selected(ld) {
        let (new_rs, rs_err) = update_roots(ld, ctx, rs.direct, rs, nil, nil, false)
        if rs_err != nil {
            return (rs, mg, rs_err)
        }
        rs = new_rs
        (mg, mg_err) = rs.graph(ld, ctx)
    }
    return (rs, mg, mg_err)
}

// edit_build_list edits the global build list by first adding every module in add
// to the existing build list, then adjusting versions (and adding or removing
// requirements as needed) until every module in mustSelect is selected at the
// given version.
// (Note that the newly-added modules might not be selected in the resulting
// build list: they could be lower than existing requirements or conflict with
// versions in mustSelect.)
// If the versions listed in mustSelect are mutually incompatible (due to one of
// the listed modules requiring a higher version of another), EditBuildList
// returns a *ConstraintError and leaves the build list in its previous state.
// On success, EditBuildList reports whether the selected version of any module
// in the build list may have been changed (possibly to or from "none") as a
// result.
export function edit_build_list(mutable ld: &Loader, ctx: context::Context, add: [module_val::Version], must_select: [module_val::Version]) -> (boolean, Error) {
    let mutable changed: boolean = false
    let mutable err: Error = nil
    let mutable rs: &Requirements = nil
    (rs, changed, err) = edit_requirements(ld, ctx, load_mod_file(ld, ctx), add, must_select)
    if err != nil {
        return (false, err)
    }
    ld.requirements = rs
    return (changed, nil)
}

function override_roots(ld: &Loader, ctx: context::Context, rs: &Requirements, replace: [module_val::Version]) -> &Requirements {
    let mutable drop = ({string: boolean})::new()
    for m in replace {
        drop[m.path] = true
    }
    let mutable roots: [module_val::Version] = nil
    for m in rs.root_modules {
        if not drop[m.path] {
            roots = roots.appending(m)
        }
    }
    roots = roots.extend(replace)
    gover::mod_sort(roots)
    return new_requirements(ld, rs.pruning, roots, rs.direct)
}

// A ConstraintError describes inconsistent constraints in EditBuildList
export struct ConstraintError {
    export conflicts: [Conflict],
}

export function (e: &ConstraintError).error() -> string {
    let mutable b = &strings::Builder {}
    b.write_string("version constraints conflict:")
    for c in e.conflicts {
        fmt::fprintf(b, "\n\t%s", c.summary())
    }
    return b.string()
}

// A Conflict is a path of requirements starting at a root or proposed root in
// the requirement graph, explaining why that root either causes a module passed
// in the mustSelect list to EditBuildList to be unattainable, or introduces an
// unresolvable error in loading the requirement graph.
export struct Conflict {
    export path: [module_val::Version],
    export constraint: module_val::Version,
    export err: Error,
}

// Conflict.unwrap_module_error returns c.Err, but unwraps it if it is a module.ModuleError
// with a version and path matching the last entry in the Path slice.
export function (c: Conflict).unwrap_module_error() -> Error {
    let (me, ok) = try_as<&module_val::ModuleError>(c.err)
    if ok and c.path.length() > 0 {
        let last = c.path[c.path.length() - 1]
        if me.path == last.path and me.version == last.version {
            return me.err
        }
    }
    return c.err
}

// Conflict.summary returns a string that describes only the first and last modules in
// the conflict path.
export function (c: Conflict).summary() -> string {
    if c.path.length() == 0 {
        return "(internal error: invalid Conflict struct)"
    }
    let first = c.path[0]
    let last = c.path[c.path.length() - 1]
    if c.path.length() == 1 {
        if c.err != nil {
            return fmt::sprintf("%s: %v", first, c.unwrap_module_error())
        }
        return fmt::sprintf("%s is above %s", first, c.constraint.version)
    }
    let mutable adverb = ""
    if c.path.length() > 2 {
        adverb = "indirectly "
    }
    if c.err != nil {
        return fmt::sprintf("%s %srequires %s: %v", first, adverb, last, c.unwrap_module_error())
    }
    return fmt::sprintf("%s %srequires %s, but %s is requested", first, adverb, last, c.constraint.version)
}

// Conflict.string returns a string that describes the full conflict path.
export function (c: Conflict).string() -> string {
    if c.path.length() == 0 {
        return "(internal error: invalid Conflict struct)"
    }
    let mutable b = &strings::Builder {}
    fmt::fprintf(b, "%v", c.path[0])
    if c.path.length() == 1 {
        fmt::fprintf(b, " found")
    } else {
        for r in c.path[1..] {
            fmt::fprintf(b, " requires\n\t%v", r)
        }
    }
    if c.constraint != module_val::Version {} {
        fmt::fprintf(b, ", but %v is requested", c.constraint.version)
    }
    if c.err != nil {
        fmt::fprintf(b, ": %v", c.unwrap_module_error())
    }
    return b.string()
}

// tidy_roots trims the root dependencies to the minimal requirements needed to
// both retain the same versions of all packages in pkgs and satisfy the
// graph-pruning invariants (if applicable).
function tidy_roots(mutable ld: &Loader, ctx: context::Context, rs: &Requirements, pkgs: [&LoadPkg]) -> (&Requirements, Error) {
    let main_module = ld.main_modules.must_get_single_main_module(ld)
    if rs.pruning == UNPRUNED {
        return tidy_unpruned_roots(ld, ctx, main_module, rs, pkgs)
    }
    return tidy_pruned_roots(ld, ctx, main_module, rs, pkgs)
}

function update_roots(ld: &Loader, ctx: context::Context, direct: {string: boolean}, rs: &Requirements, pkgs: [&LoadPkg], add: [module_val::Version], roots_imported: boolean) -> (&Requirements, Error) {
    when rs.pruning is {
        UNPRUNED => {
            return update_unpruned_roots(ld, ctx, direct, rs, add)
        }
        PRUNED => {
            return update_pruned_roots(ld, ctx, direct, rs, pkgs, add, roots_imported)
        }
        WORKSPACE => {
            return update_workspace_roots(ld, ctx, direct, rs, add)
        }
        _ => {
            panic(fmt::sprintf("unsupported pruning mode: %v", rs.pruning))
        }
    }
}

function update_workspace_roots(ld: &Loader, ctx: context::Context, direct: {string: boolean}, mutable rs: &Requirements, add: [module_val::Version]) -> (&Requirements, Error) {
    if add.length() != 0 {
        panic("add is not empty")
    }
    let mutable new_rs = new_requirements(ld, WORKSPACE, rs.root_modules, direct)
    {
        let cached = rs.graph_field.load()
        if cached != nil {
            new_rs.graph_once.do(function() {
                new_rs.graph_field.store(cached)
            })
        }
    }
    return (new_rs, nil)
}

// tidy_pruned_roots returns a minimal set of root requirements that maintains the
// invariants of the go.mod file needed to support graph pruning for the given
// packages:
// 1. For each package marked with pkgInAll, the module path that provided that
// package is included as a root.
// 2. For all packages, the module that provided that package either remains
// selected at the same version or is upgraded by the dependencies of a
// root.
// If any module that provided a package has been upgraded above its previous
// version, the caller may need to reload and recompute the package graph.
// To ensure that the loading process eventually converges, the caller should
// add any needed roots from the tidy root set (without removing existing untidy
// roots) until the set of roots has converged.
function tidy_pruned_roots(ld: &Loader, ctx: context::Context, main_module: module_val::Version, mutable old: &Requirements, pkgs: [&LoadPkg]) -> (&Requirements, Error) {
    let mutable roots: [module_val::Version] = nil
    let mutable path_is_root = { main_module.path: true }
    {
        let (v, ok) = old.root_selected(ld, "go")
        if ok {
            roots = roots.appending(module_val::Version { path: "go", version: v })
            path_is_root["go"] = true
        }
    }
    {
        let (v, ok) = old.root_selected(ld, "toolchain")
        if ok {
            roots = roots.appending(module_val::Version { path: "toolchain", version: v })
            path_is_root["toolchain"] = true
        }
    }
    let mutable queue: [&LoadPkg] = nil
    let mutable queued = ({&LoadPkg: boolean})::new()
    for pkg in pkgs {
        if not pkg.flags.has(PKG_IN_ALL) {
            continue
        }
        if pkg.from_external_module(ld) and not path_is_root[pkg.mod.path] {
            roots = roots.appending(pkg.mod)
            path_is_root[pkg.mod.path] = true
        }
        queue = queue.appending(pkg)
        queued[pkg] = true
    }
    gover::mod_sort(roots)
    let mutable tidy = new_requirements(ld, PRUNED, roots, old.direct)
    while queue.length() > 0 {
        roots = tidy.root_modules
        let (mutable mg, err) = tidy.graph(ld, ctx)
        if err != nil {
            return (nil, err)
        }
        let prev_queue = queue
        queue = nil
        for pkg in prev_queue {
            let m = pkg.mod
            if m.path == "" {
                continue
            }
            for dep in pkg.imports {
                if not queued[dep] {
                    queue = queue.appending(dep)
                    queued[dep] = true
                }
            }
            if pkg.test != nil and not queued[pkg.test] {
                queue = queue.appending(pkg.test)
                queued[pkg.test] = true
            }
            if not path_is_root[m.path] {
                {
                    let s = mg.selected(m.path)
                    if gover::mod_compare(m.path, s, m.version) < 0 {
                        roots = roots.appending(m)
                        path_is_root[m.path] = true
                    }
                }
            }
        }
        if roots.length() > tidy.root_modules.length() {
            gover::mod_sort(roots)
            tidy = new_requirements(ld, PRUNED, roots, tidy.direct)
        }
    }
    roots = tidy.root_modules
    let (_, mutable err) = tidy.graph(ld, ctx)
    if err != nil {
        return (nil, err)
    }
    let mutable q = par::new_queue(runtime::gomaxprocs(0))
    loop {
        let mutable disambiguate_root = sync::Map {}
        for pkg in pkgs {
            if pkg.mod.path == "" or path_is_root[pkg.mod.path] {
                continue
            }
            let pkg = pkg
            q.add(function() {
                let skip_mod_file = true
                let (_, _, _, _, err) = import_from_modules(ld, ctx, pkg.path, tidy, nil, skip_mod_file)
                {
                    let (_, ok) = errors::as_type<&AmbiguousImportError>(err)
                    if ok {
                        disambiguate_root.store(pkg.mod, true)
                    }
                }
            })
        }
        q.idle().receive()
        disambiguate_root.range(function(k: any, _: any) -> boolean {
            let m = assert_as<module_val::Version>(k)
            roots = roots.appending(m)
            path_is_root[m.path] = true
            return true
        })
        if roots.length() > tidy.root_modules.length() {
            module_val::sort(roots)
            tidy = new_requirements(ld, PRUNED, roots, tidy.direct)
            (_, err) = tidy.graph(ld, ctx)
            if err != nil {
                return (nil, err)
            }
            continue
        }
        break
    }
    return (tidy, nil)
}

// update_pruned_roots returns a set of root requirements that maintains the
// invariants of the go.mod file needed to support graph pruning:
// 1. The selected version of the module providing each package marked with
// either pkgInAll or pkgIsRoot is included as a root.
// Note that certain root patterns (such as '...') may explode the root set
// to contain every module that provides any package imported (or merely
// required) by any other module.
// 2. Each root appears only once, at the selected version of its path
// (if rs.graph is non-nil) or at the highest version otherwise present as a
// root (otherwise).
// 3. Every module path that appears as a root in rs remains a root.
// 4. Every version in add is selected at its given version unless upgraded by
// (the dependencies of) an existing root or another module in add.
// The packages in pkgs are assumed to have been loaded from either the roots of
// rs or the modules selected in the graph of rs.
// The above invariants together imply the graph-pruning invariants for the
// go.mod file:
// 1. (The import invariant.) Every module that provides a package transitively
// imported by any package or test in the main module is included as a root.
// This follows by induction from (1) and (3) above. Transitively-imported
// packages loaded during this invocation are marked with pkgInAll (1),
// and by hypothesis any transitively-imported packages loaded in previous
// invocations were already roots in rs (3).
// 2. (The argument invariant.) Every module that provides a package matching
// an explicit package pattern is included as a root. This follows directly
// from (1): packages matching explicit package patterns are marked with
// pkgIsRoot.
// 3. (The completeness invariant.) Every module that contributed any package
// to the build is required by either the main module or one of the modules
// it requires explicitly. This invariant is left up to the caller, who must
// not load packages from outside the module graph but may add roots to the
// graph, but is facilitated by (3). If the caller adds roots to the graph in
// order to resolve missing packages, then updatePrunedRoots will retain them,
// the selected versions of those roots cannot regress, and they will
// eventually be written back to the main module's go.mod file.
// (See https://golang.org/design/36460-lazy-module-loading#invariants for more
// detail.)
function update_pruned_roots(mutable ld: &Loader, ctx: context::Context, direct: {string: boolean}, mutable rs: &Requirements, pkgs: [&LoadPkg], add: [module_val::Version], roots_imported: boolean) -> (&Requirements, Error) {
    let mutable roots = rs.root_modules
    let mutable roots_upgraded = false
    let mutable spot_check_root = ({module_val::Version: boolean})::new()
    let mutable need_sort = false
    for pkg in pkgs {
        if not pkg.from_external_module(ld) {
            continue
        }
        when {
            pkg.flags.has(PKG_IN_ALL) => {
            }
            roots_imported and pkg.flags.has(PKG_FROM_ROOT) => {
            }
            pkg.flags.has(PKG_IS_ROOT) => {
            }
            _ => {
                continue
            }
        }
        {
            let (_, ok) = rs.root_selected(ld, pkg.mod.path)
            if ok {
                spot_check_root[pkg.mod] = true
            } else {
                roots = roots.appending(pkg.mod)
                roots_upgraded = true
                need_sort = true
            }
        }
    }
    for m in add {
        {
            let (v, ok) = rs.root_selected(ld, m.path)
            if not ok or gover::mod_compare(m.path, v, m.version) < 0 {
                roots = roots.appending(m)
                roots_upgraded = true
                need_sort = true
            }
        }
    }
    if need_sort {
        gover::mod_sort(roots)
    }
    loop {
        let mutable mg: &ModuleGraph = nil
        if roots_upgraded {
            if must_have_complete_requirements(ld) {
                return (rs, err_go_mod_dirty)
            }
            rs = new_requirements(ld, PRUNED, roots, direct)
            let mutable err: Error = nil
            (mg, err) = rs.graph(ld, ctx)
            if err != nil {
                return (rs, err)
            }
        } else {
            if rs.graph_field.load() != nil {
                (mg, _) = rs.graph(ld, ctx)
            } else if cfg::build_mod == "vendor" {
                panic("internal error: rs.graph is unexpectedly nil with -mod=vendor")
            } else if not spot_check_roots(ld, ctx, rs, spot_check_root) {
                let mutable err: Error = nil
                (mg, err) = rs.graph(ld, ctx)
                if err != nil {
                    return (rs, err)
                }
            }
        }
        roots = ([module_val::Version])::with_capacity(rs.root_modules.length())
        roots_upgraded = false
        let mutable in_root_paths = ({string: boolean})::with_capacity(rs.root_modules.length() + 1)
        for mm in ld.main_modules.versions() {
            in_root_paths[mm.path] = true
        }
        for m in rs.root_modules {
            if in_root_paths[m.path] {
                continue
            }
            let mutable v: string = ""
            if mg == nil {
                (v, _) = rs.root_selected(ld, m.path)
            } else {
                v = mg.selected(m.path)
            }
            roots = roots.appending(module_val::Version { path: m.path, version: v })
            in_root_paths[m.path] = true
            if v != m.version {
                roots_upgraded = true
            }
        }
        if not roots_upgraded {
            if cfg::build_mod != "mod" {
                return (rs, nil)
            }
            break
        }
    }
    if rs.pruning == PRUNED and slices::equal(roots, rs.root_modules) and maps::equal(direct, rs.direct) {
        return (rs, nil)
    }
    return (new_requirements(ld, PRUNED, roots, direct), nil)
}

// spot_check_roots reports whether the versions of the roots in rs satisfy the
// explicit requirements of the modules in mods.
function spot_check_roots(ld: &Loader, mutable ctx: context::Context, mutable rs: &Requirements, mods: {module_val::Version: boolean}) -> boolean {
    let mutable cancel: context::CancelFunc = nil
    (ctx, cancel) = context::with_cancel(ctx)
    defer cancel()
    let mutable work = par::new_queue(runtime::gomaxprocs(0))
    for m in mods.keys() {
        let m = m
        work.add(function() {
            if ctx.err() != nil {
                return
            }
            let (summary, err) = go_mod_summary(ld, m)
            if err != nil {
                cancel()
                return
            }
            for r in summary.require {
                {
                    let (v, ok) = rs.root_selected(ld, r.path)
                    if ok and gover::mod_compare(r.path, v, r.version) < 0 {
                        cancel()
                        return
                    }
                }
            }
        })
    }
    work.idle().receive()
    if ctx.err() != nil {
        return false
    }
    return true
}

// tidy_unpruned_roots returns a minimal set of root requirements that maintains
// the selected version of every module that provided or lexically could have
// provided a package in pkgs, and includes the selected version of every such
// module in direct as a root.
function tidy_unpruned_roots(ld: &Loader, ctx: context::Context, main_module: module_val::Version, mutable old: &Requirements, pkgs: [&LoadPkg]) -> (&Requirements, Error) {
    let mutable keep: [module_val::Version] = nil
    let mutable kept_path = ({string: boolean})::new()
    let mutable root_paths: [string] = nil
    let mutable in_root_paths = ({string: boolean})::new()
    let mutable alt_mods = ({string: string})::new()
    {
        let (v, ok) = old.root_selected(ld, "go")
        if ok {
            keep = keep.appending(module_val::Version { path: "go", version: v })
            kept_path["go"] = true
        }
    }
    {
        let (v, ok) = old.root_selected(ld, "toolchain")
        if ok {
            keep = keep.appending(module_val::Version { path: "toolchain", version: v })
            kept_path["toolchain"] = true
        }
    }
    for pkg in pkgs {
        if not pkg.from_external_module(ld) {
            continue
        }
        {
            let m = pkg.mod
            if not kept_path[m.path] {
                keep = keep.appending(m)
                kept_path[m.path] = true
                if old.direct[m.path] and not in_root_paths[m.path] {
                    root_paths = root_paths.appending(m.path)
                    in_root_paths[m.path] = true
                }
            }
        }
        for m in pkg.alt_mods {
            alt_mods[m.path] = m.version
        }
    }
    let mutable reqs = &MvsReqs { ld: ld, roots: keep }
    let (mutable min, mutable err) = mvs::req(main_module, root_paths, reqs)
    if err != nil {
        return (nil, err)
    }
    let mutable build_list: [module_val::Version] = nil
    (build_list, err) = mvs::build_list([main_module], reqs)
    if err != nil {
        return (nil, err)
    }
    let mutable kept_alt_mod = false
    for m in build_list {
        {
            let (v, ok) = alt_mods[m.path]
            if ok and gover::mod_compare(m.path, m.version, v) < 0 {
                keep = keep.appending(module_val::Version { path: m.path, version: v })
                kept_alt_mod = true
            }
        }
    }
    if kept_alt_mod {
        reqs.roots = keep
        (min, err) = mvs::req(main_module, root_paths, reqs)
        if err != nil {
            return (nil, err)
        }
    }
    return (new_requirements(ld, UNPRUNED, min, old.direct), nil)
}

// update_unpruned_roots returns a set of root requirements that includes the selected
// version of every module path in direct as a root, and maintains the selected
// version of every module selected in the graph of rs.
// The roots are updated such that:
// 1. The selected version of every module path in direct is included as a root
// (if it is not "none").
// 2. Each root is the selected version of its path. (We say that such a root
// set is “consistent”.)
// 3. Every version selected in the graph of rs remains selected unless upgraded
// by a dependency in add.
// 4. Every version in add is selected at its given version unless upgraded by
// (the dependencies of) an existing root or another module in add.
function update_unpruned_roots(mutable ld: &Loader, ctx: context::Context, direct: {string: boolean}, mutable rs: &Requirements, add: [module_val::Version]) -> (&Requirements, Error) {
    let (mutable mg, err) = rs.graph(ld, ctx)
    if err != nil {
        return (rs, err)
    }
    if must_have_complete_requirements(ld) {
        if rs == nil {
            return (rs, err_go_mod_dirty)
        }
        for m in rs.root_modules {
            if m.version != mg.selected(m.path) {
                return (rs, err_go_mod_dirty)
            }
        }
        for m in add {
            if m.version != mg.selected(m.path) {
                return (rs, err_go_mod_dirty)
            }
        }
        for m_path in direct.keys() {
            {
                let (_, ok) = rs.root_selected(ld, m_path)
                if not ok {
                    return (rs, err_go_mod_dirty)
                }
            }
        }
        return (rs, nil)
    }
    let mutable root_paths: [string] = nil
    let mutable in_root_paths = ({string: boolean})::new()
    for root in rs.root_modules {
        if not in_root_paths[root.path] and mg.selected(root.path) == root.version {
            root_paths = root_paths.appending(root.path)
            in_root_paths[root.path] = true
        }
    }
    let keep = mg.build_list()[ld.main_modules.len()..].extend(add)
    for m in keep {
        if direct[m.path] and not in_root_paths[m.path] {
            root_paths = root_paths.appending(m.path)
            in_root_paths[m.path] = true
        }
    }
    let mutable roots: [module_val::Version] = nil
    for main_module in ld.main_modules.versions() {
        let (min, err) = mvs::req(main_module, root_paths, &MvsReqs { ld: ld, roots: keep })
        if err != nil {
            return (rs, err)
        }
        roots = roots.extend(min)
    }
    if ld.main_modules.len() > 1 {
        gover::mod_sort(roots)
    }
    if rs.pruning == UNPRUNED and slices::equal(roots, rs.root_modules) and maps::equal(direct, rs.direct) {
        return (rs, nil)
    }
    return (new_requirements(ld, UNPRUNED, roots, direct), nil)
}

// convert_pruning returns a version of rs with the given pruning behavior.
// If rs already has the given pruning, convertPruning returns rs unmodified.
function convert_pruning(mutable ld: &Loader, ctx: context::Context, mutable rs: &Requirements, pruning: ModPruning) -> (&Requirements, Error) {
    if rs.pruning == pruning {
        return (rs, nil)
    } else if rs.pruning == WORKSPACE or pruning == WORKSPACE {
        panic("attempting to convert to/from workspace pruning and another pruning type")
    }
    if pruning == UNPRUNED {
        return update_unpruned_roots(ld, ctx, rs.direct, rs, nil)
    }
    let (mutable mg, err) = rs.graph(ld, ctx)
    if err != nil {
        return (rs, err)
    }
    return (new_requirements(ld, PRUNED, mg.build_list()[ld.main_modules.len()..], rs.direct), nil)
}
