// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/internal/modload/list.go
module modload

import bytes
import context
import encoding.json
import errors
import fmt
import io
import os
import runtime
import strings
import cmd.go.internal.base
import cmd.go.internal.cfg
import cmd.go.internal.gover
import cmd.go.internal.modfetch.codehost
import cmd.go.internal.modinfo
import cmd.go.internal.search
import cmd.internal.par
import cmd.internal.pkgpattern
import "golang.org/x/mod/module" as module_val

export type ListMode = integer

export const LIST_U: ListMode = 1

export const LIST_RETRACTED: ListMode = 2

export const LIST_DEPRECATED: ListMode = 4

export const LIST_VERSIONS: ListMode = 8

export const LIST_RETRACTED_VERSIONS: ListMode = 16

// list_modules returns a description of the modules matching args, if known,
// along with any error preventing additional matches from being identified.
// The returned slice can be nonempty even if the error is non-nil.
export function list_modules(mutable ld: &Loader, ctx: context::Context, args: [string], mode: ListMode, reuse_file: string) -> ([&modinfo::ModulePublic], Error) {
    let mutable reuse: {module_val::Version: &modinfo::ModulePublic} = nil
    if reuse_file != "" {
        let (data, err) = os::read_file(reuse_file)
        if err != nil {
            return (nil, err)
        }
        let mutable dec = json::new_decoder(bytes::new_reader(data))
        reuse = ({module_val::Version: &modinfo::ModulePublic})::new()
        loop {
            let mutable m = modinfo::ModulePublic {}
            {
                let err = dec.decode(&m)
                if err != nil {
                    if err == io::eof {
                        break
                    }
                    return (nil, fmt::errorf("parsing %s: %v", reuse_file, err))
                }
            }
            if m.origin == nil {
                continue
            }
            m.reuse = true
            reuse[module_val::Version { path: m.path, version: m.version }] = &m
            if m.query != "" {
                reuse[module_val::Version { path: m.path, version: m.query }] = &m
            }
        }
    }
    let (rs, mods, mutable err) = list_modules_inner(ld, ctx, load_mod_file(ld, ctx), args, mode, reuse)
    struct Token {}
    let sem = Channel<Token>::new(runtime::gomaxprocs(0))
    if mode != 0 {
        for m in mods {
            if m.reuse {
                continue
            }
            let add = function(m: &modinfo::ModulePublic) {
                sem.send(Token {})
                concurrently { function() {
                    if mode & LIST_U != 0 {
                        add_update(ld, ctx, m)
                    }
                    if mode & LIST_VERSIONS != 0 {
                        add_versions(ld, ctx, m, mode & LIST_RETRACTED_VERSIONS != 0)
                    }
                    if mode & LIST_RETRACTED != 0 {
                        add_retraction(ld, ctx, m)
                    }
                    if mode & LIST_DEPRECATED != 0 {
                        add_deprecation(ld, ctx, m)
                    }
                    sem.receive()
                }() }
            }
            add(m)
            if m.replace != nil {
                add(m.replace)
            }
        }
    }
    {
        let mutable n = sem.capacity()
        while n > 0 {
            sem.send(Token {})
            n -= 1
        }
    }
    if err == nil {
        ld.requirements = rs
        if not explicit_write_go_mod and mode & LIST_U == 0 {
            err = commit_requirements(ld, ctx, WriteOpts {})
        }
    }
    return (mods, err)
}

function list_modules_inner(mutable ld: &Loader, ctx: context::Context, mutable rs: &Requirements, args: [string], mode: ListMode, reuse: {module_val::Version: &modinfo::ModulePublic}) -> (&Requirements, [&modinfo::ModulePublic], Error) {
    let mutable mods: [&modinfo::ModulePublic] = nil
    let mutable mg_err: Error = nil
    if args.length() == 0 {
        let mutable ms: [&modinfo::ModulePublic] = nil
        for m in ld.main_modules.versions() {
            if gover::is_toolchain(m.path) {
                continue
            }
            ms = ms.appending(module_info_inner(ld, ctx, rs, m, mode, reuse))
        }
        return (rs, ms, nil)
    }
    let mutable need_full_graph = false
    for arg in args {
        if strings::contains(arg, "\\") {
            base::fatalf("go: module paths never use backslash")
        }
        if search::is_relative_path(arg) {
            base::fatalf("go: cannot use relative path %s to specify module", arg)
        }
        if arg == "all" or strings::contains(arg, "...") {
            need_full_graph = true
            if not ld.has_mod_root() {
                base::fatalf("go: cannot match %q: %v", arg, new_no_main_modules_error(ld))
            }
            continue
        }
        let (path, vers, found, err) = parse_path_version(arg)
        if err != nil {
            base::fatalf("go: %v", err)
        }
        if found {
            if vers == "upgrade" or vers == "patch" {
                {
                    let (_, ok) = rs.root_selected(ld, path)
                    if not ok or rs.pruning == UNPRUNED {
                        need_full_graph = true
                        if not ld.has_mod_root() {
                            base::fatalf("go: cannot match %q: %v", arg, new_no_main_modules_error(ld))
                        }
                    }
                }
            }
            continue
        }
        {
            let (_, ok) = rs.root_selected(ld, arg)
            if not ok or rs.pruning == UNPRUNED {
                need_full_graph = true
                if mode & LIST_VERSIONS == 0 and not ld.has_mod_root() {
                    base::fatalf("go: cannot match %q without -versions or an explicit version: %v", arg, new_no_main_modules_error(ld))
                }
            }
        }
    }
    let mutable mg: &ModuleGraph = nil
    if need_full_graph {
        (rs, mg, mg_err) = expand_graph(ld, ctx, rs)
    }
    let mutable matched_module = ({module_val::Version: boolean})::new()
    for arg in args {
        let (path, vers, found, err) = parse_path_version(arg)
        if err != nil {
            base::fatalf("go: %v", err)
        }
        if found {
            let mutable current: string = ""
            if mg == nil {
                (current, _) = rs.root_selected(ld, path)
            } else {
                current = mg.selected(path)
            }
            if current == "none" and mg_err != nil {
                if vers == "upgrade" or vers == "patch" {
                    continue
                }
            }
            let mutable allowed = ld.check_allowed
            if is_revision_query(path, vers) or mode & LIST_RETRACTED != 0 {
                allowed = nil
            }
            let (info, err) = query_reuse(ld, ctx, path, vers, current, allowed, reuse)
            if err != nil {
                let mutable origin: &codehost::Origin = nil
                if info != nil {
                    origin = info.origin
                }
                mods = mods.appending(&modinfo::ModulePublic { path: path, version: vers, error: modinfo_error(path, vers, err), origin: origin })
                continue
            }
            let no_rs: &Requirements = nil
            let mutable mod = module_info_inner(ld, ctx, no_rs, module_val::Version { path: path, version: info.version }, mode, reuse)
            if vers != mod.version {
                mod.query = vers
            }
            mod.origin = info.origin
            mods = mods.appending(mod)
            continue
        }
        let mutable match: (string) -> boolean = nil
        if arg == "all" {
            match = function(p: string) -> boolean {
                return not gover::is_toolchain(p)
            }
        } else if strings::contains(arg, "...") {
            let mp = pkgpattern::match_pattern(arg)
            match = function(p: string) -> boolean {
                return mp(p) and not gover::is_toolchain(p)
            }
        } else {
            let mutable v: string = ""
            if mg == nil {
                let mutable ok: boolean = false
                (v, ok) = rs.root_selected(ld, arg)
                if not ok {
                    panic(fmt::sprintf("internal error: root requirement expected but not found for %v", arg))
                }
            } else {
                v = mg.selected(arg)
            }
            if v == "none" and mg_err != nil {
                continue
            }
            if v != "none" {
                mods = mods.appending(module_info_inner(ld, ctx, rs, module_val::Version { path: arg, version: v }, mode, reuse))
            } else if cfg::build_mod == "vendor" {
                mods = mods.appending(&modinfo::ModulePublic { path: arg, error: modinfo_error(arg, "", errors::new("can't resolve module using the vendor directory\n\t(Use -mod=mod or -mod=readonly to bypass.)")) })
            } else if mode & LIST_VERSIONS != 0 {
                mods = mods.appending(&modinfo::ModulePublic { path: arg })
            } else {
                mods = mods.appending(&modinfo::ModulePublic { path: arg, error: modinfo_error(arg, "", errors::new("not a known dependency")) })
            }
            continue
        }
        let mutable matches: [module_val::Version] = nil
        for m in mg.build_list() {
            if match(m.path) {
                if not matched_module[m] {
                    matched_module[m] = true
                    matches = matches.appending(m)
                }
            }
        }
        if matches.length() == 0 {
            fmt::fprintf(os::stderr, "warning: pattern %q matched no module dependencies\n", arg)
        }
        let mutable q = par::new_queue(runtime::gomaxprocs(0))
        let mutable fetched_mods = ([&modinfo::ModulePublic])::with_length(matches.length())
        for (i, m) in matches {
            q.add(function() {
                fetched_mods[i] = module_info_inner(ld, ctx, rs, m, mode, reuse)
            })
        }
        q.idle().receive()
        mods = mods.extend(fetched_mods)
    }
    return (rs, mods, mg_err)
}

// modinfo_error wraps an error to create an error message in
// modinfo.ModuleError with minimal redundancy.
function modinfo_error(path: string, vers: string, mutable err: Error) -> &modinfo::ModuleError {
    {
        let (_, ok) = errors::as_type<&NoMatchingVersionError>(err)
        if ok {
            err = &module_val::ModuleError { path: path, err: err }
        } else {
            {
                let (_, ok) = errors::as_type<&module_val::ModuleError>(err)
                if not ok {
                    err = &module_val::ModuleError { path: path, version: vers, err: err }
                }
            }
        }
    }
    return &modinfo::ModuleError { err: err.error() }
}

// parse_path_version parses arg expecting arg to be path@version. If there is no
// '@' in arg, found is false, vers is "", and path is arg. This mirrors the
// typical usage of strings.Cut. ParsePathVersion is meant to be a general
// replacement for strings.Cut in module version parsing. If the version is
// invalid, an error is returned. The version is considered invalid if it is
// prefixed with '-' or '/', which can cause security problems when constructing
// commands to execute that use the version.
export function parse_path_version(arg: string) -> (string, string, boolean, Error) {
    let mutable path: string = ""
    let mutable vers: string = ""
    let mutable found: boolean = false
    (path, vers, found) = strings::cut(arg, "@")
    if not found {
        return (arg, "", false, nil)
    }
    if vers.length() > 0 and (vers[0] == '-' or vers[0] == '/') {
        return ("", "", false, fmt::errorf("invalid module version %q", vers))
    }
    return (path, vers, true, nil)
}
