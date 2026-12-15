// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/cmd/go/internal/modload/build.x
module modload

import context
import encoding.hex
import errors
import fmt
import io.fs
import os
import path.filepath
import cmd.x.internal.base
import cmd.x.internal.cfg
import cmd.x.internal.gover
import cmd.x.internal.modfetch
import cmd.x.internal.modfetch.codehost
import cmd.x.internal.modindex
import cmd.x.internal.modinfo
import cmd.x.internal.search
import "golang.org/x/mod/module" as module_val

let (info_start, _) = hex::decode_string("3077af0c9274080241e1c107e6d618e6")

let (info_end, _) = hex::decode_string("f932433186182072008242104116d8f2")

function is_standard_import_path(path: string) -> boolean {
    return find_standard_import_path(path) != ""
}

function find_standard_import_path(path: string) -> string {
    if path == "" {
        panic("findStandardImportPath called with empty path")
    }
    if search::is_standard_import_path(path) {
        if modindex::is_standard_package(cfg::goroot, cfg::build_context.compiler, path) {
            return filepath::join(cfg::goroot, "src", path)
        }
    }
    return ""
}

// package_module_info returns information about the module that provides
// a given package. If modules are not enabled or if the package is in the
// standard library or if the package was not successfully loaded with
// LoadPackages or ImportFromFiles, nil is returned.
export function package_module_info(mutable ld: &Loader, ctx: context::Context, pkgpath: string) -> &modinfo::ModulePublic {
    if is_standard_import_path(pkgpath) or not ld.enabled() {
        return nil
    }
    let (m, ok) = find_module(ld.pkg_loader, pkgpath)
    if not ok {
        return nil
    }
    let rs = load_mod_file(ld, ctx)
    return module_info_inner(ld, ctx, rs, m, 0, nil)
}

// package_mod_root returns the module root directory for the module that provides
// a given package. If modules are not enabled or if the package is in the
// standard library or if the package was not successfully loaded with
// LoadPackages or ImportFromFiles, the empty string is returned.
export function package_mod_root(mutable ld: &Loader, ctx: context::Context, pkgpath: string) -> string {
    if is_standard_import_path(pkgpath) or not ld.enabled() or cfg::build_mod == "vendor" {
        return ""
    }
    let (m, ok) = find_module(ld.pkg_loader, pkgpath)
    if not ok {
        return ""
    }
    let (root, _, err) = fetch(ld, ctx, m)
    if err != nil {
        return ""
    }
    return root
}

export function module_info(mutable ld: &Loader, ctx: context::Context, mutable path: string) -> &modinfo::ModulePublic {
    if not ld.enabled() {
        return nil
    }
    let mutable vers: string = ""
    let mutable found: boolean = false
    let mutable err: Error = nil
    (path, vers, found, err) = parse_path_version(path)
    if err != nil {
        return &modinfo::ModulePublic { path: path, error: &modinfo::ModuleError { err: err.error() } }
    }
    if found {
        let m = module_val::Version { path: path, version: vers }
        return module_info_inner(ld, ctx, nil, m, 0, nil)
    }
    let mutable rs = load_mod_file(ld, ctx)
    let mutable v: string = ""
    let mutable ok: boolean = false
    if rs.pruning == PRUNED {
        (v, ok) = rs.root_selected(ld, path)
    }
    if not ok {
        let (mutable mg, err) = rs.graph(ld, ctx)
        if err != nil {
            base::fatal(err)
        }
        v = mg.selected(path)
    }
    if v == "none" {
        return &modinfo::ModulePublic { path: path, error: &modinfo::ModuleError { err: "module not in current build" } }
    }
    return module_info_inner(ld, ctx, rs, module_val::Version { path: path, version: v }, 0, nil)
}

// add_update fills in m.Update if an updated version is available.
function add_update(ld: &Loader, ctx: context::Context, mutable m: &modinfo::ModulePublic) {
    if m.version == "" {
        return
    }
    let (mutable info, err) = query(ld, ctx, m.path, "upgrade", m.version, ld.check_allowed)
    {
        let (_, ok) = errors::as_type<&NoMatchingVersionError>(err)
        if ok or errors::is(err, fs::err_not_exist) or errors::is(err, err_disallowed) {
            return
        } else if err != nil {
            if m.error == nil {
                m.error = &modinfo::ModuleError { err: err.error() }
            }
            return
        }
    }
    if gover::mod_compare(m.path, info.version, m.version) > 0 {
        m.update = &modinfo::ModulePublic { path: m.path, version: info.version, time: &info.time }
    }
}

// merge_origin returns the union of data from two origins,
// returning either a new origin or one of its unmodified arguments.
// If the two origins conflict including if either is nil,
// mergeOrigin returns nil.
function merge_origin(m1: &codehost::Origin, m2: &codehost::Origin) -> &codehost::Origin {
    if m1 == nil or m2 == nil {
        return nil
    }
    if m2.vcs != m1.vcs or m2.url != m1.url or m2.subdir != m1.subdir {
        return nil
    }
    let mutable merged = *m1
    if m2.hash != "" {
        if m1.hash != "" and m1.hash != m2.hash {
            return nil
        }
        merged.hash = m2.hash
    }
    if m2.tag_sum != "" {
        if m1.tag_sum != "" and (m1.tag_sum != m2.tag_sum or m1.tag_prefix != m2.tag_prefix) {
            return nil
        }
        merged.tag_sum = m2.tag_sum
        merged.tag_prefix = m2.tag_prefix
    }
    if m2.repo_sum != "" {
        if m1.repo_sum != "" and m1.repo_sum != m2.repo_sum {
            return nil
        }
        merged.repo_sum = m2.repo_sum
    }
    if m2.ref != "" {
        if m1.ref != "" and m1.ref != m2.ref {
            return nil
        }
        merged.ref = m2.ref
    }
    when {
        merged == *m1 => {
            return m1
        }
        merged == *m2 => {
            return m2
        }
        _ => {
            let mutable clone = merged
            return &clone
        }
    }
}

// add_versions fills in m.Versions with the list of known versions.
// Excluded versions will be omitted. If listRetracted is false, retracted
// versions will also be omitted.
function add_versions(ld: &Loader, ctx: context::Context, mutable m: &modinfo::ModulePublic, list_retracted: boolean) {
    let mutable allowed = ld.check_allowed
    if list_retracted {
        allowed = ld.check_exclusions
    }
    let (v, origin, err) = versions(ld, ctx, m.path, allowed)
    if err != nil and m.error == nil {
        m.error = &modinfo::ModuleError { err: err.error() }
    }
    m.versions = v
    m.origin = merge_origin(m.origin, origin)
}

// add_retraction fills in m.Retracted if the module was retracted by its author.
// m.Error is set if there's an error loading retraction information.
function add_retraction(mutable ld: &Loader, ctx: context::Context, mutable m: &modinfo::ModulePublic) {
    if m.version == "" {
        return
    }
    let err = ld.check_retractions(ctx, module_val::Version { path: m.path, version: m.version })
    if err == nil {
        return
    } else {
        {
            let (_, ok) = errors::as_type<&NoMatchingVersionError>(err)
            if ok or errors::is(err, fs::err_not_exist) {
                return
            } else {
                {
                    let (retract_err, ok) = errors::as_type<&ModuleRetractedError>(err)
                    if ok {
                        if retract_err.rationale.length() == 0 {
                            m.retracted = ["retracted by module author"]
                        } else {
                            m.retracted = retract_err.rationale
                        }
                    } else if m.error == nil {
                        m.error = &modinfo::ModuleError { err: err.error() }
                    }
                }
            }
        }
    }
}

// add_deprecation fills in m.Deprecated if the module was deprecated by its
// author. m.Error is set if there's an error loading deprecation information.
function add_deprecation(ld: &Loader, ctx: context::Context, mutable m: &modinfo::ModulePublic) {
    let (deprecation, err) = check_deprecation(ld, ctx, module_val::Version { path: m.path, version: m.version })
    {
        let (_, ok) = errors::as_type<&NoMatchingVersionError>(err)
        if ok or errors::is(err, fs::err_not_exist) {
            return
        }
    }
    if err != nil {
        if m.error == nil {
            m.error = &modinfo::ModuleError { err: err.error() }
        }
        return
    }
    m.deprecated = deprecation
}

// module_info_inner returns information about module m, loaded from the requirements
// in rs (which may be nil to indicate that m was not loaded from a requirement
// graph).
function module_info_inner(mutable ld: &Loader, ctx: context::Context, rs: &Requirements, m: module_val::Version, mode: ListMode, reuse: {module_val::Version: &modinfo::ModulePublic}) -> &modinfo::ModulePublic {
    if m.version == "" and ld.main_modules.contains(m.path) {
        let mutable info = &modinfo::ModulePublic { path: m.path, version: m.version, main: true }
        {
            let (v, ok) = raw_go_version.load(m)
            if ok {
                info.go_version = assert_as<string>(v)
            } else {
                panic("internal error: GoVersion not set for main module")
            }
        }
        {
            let mod_root = ld.main_modules.mod_root(m)
            if mod_root != "" {
                info.dir = mod_root
                info.go_mod = mod_file_path(mod_root)
            }
        }
        return info
    }
    let mutable info = &modinfo::ModulePublic { path: m.path, version: m.version, indirect: rs != nil and not rs.direct[m.path] }
    {
        let (v, ok) = raw_go_version.load(m)
        if ok {
            info.go_version = assert_as<string>(v)
        }
    }
    let complete_from_mod_cache = function(mutable m: &modinfo::ModulePublic) {
        if gover::is_toolchain(m.path) {
            return
        }
        let checksum_ok = function(suffix: string) -> boolean {
            return rs == nil or m.version == "" or not must_have_sums(ld) or modfetch::have_sum(ld.fetcher(), module_val::Version { path: m.path, version: m.version + suffix })
        }
        let mod = module_val::Version { path: m.path, version: m.version }
        if m.version != "" {
            {
                let old = reuse[mod]
                if old != nil {
                    {
                        let err = check_reuse(ld, ctx, mod, old.origin)
                        if err == nil {
                            *m = *old
                            m.query = ""
                            m.dir = ""
                            return
                        }
                    }
                }
            }
            {
                let (mutable q, err) = query(ld, ctx, m.path, m.version, "", nil)
                if err != nil {
                    m.error = &modinfo::ModuleError { err: err.error() }
                } else {
                    m.version = q.version
                    m.time = &q.time
                }
            }
        }
        if m.go_version == "" and checksum_ok("/go.mod") {
            {
                let (summary, err) = raw_go_mod_summary(ld, mod)
                if err == nil and summary.go_version != "" {
                    m.go_version = summary.go_version
                }
            }
        }
        if m.version != "" {
            if checksum_ok("/go.mod") {
                let (gomod, err) = modfetch::cache_path(ctx, mod, "mod")
                if err == nil {
                    {
                        let (info, err) = os::stat(gomod)
                        if err == nil and info.mode().is_regular() {
                            m.go_mod = gomod
                        }
                    }
                }
                {
                    let (gomodsum, ok) = ld.fetcher_field.recorded_sum(modkey(mod))
                    if ok {
                        m.go_mod_sum = gomodsum
                    }
                }
            }
            if checksum_ok("") {
                let (dir, err) = modfetch::download_dir(ctx, mod)
                if err == nil {
                    m.dir = dir
                }
                {
                    let (sum, ok) = ld.fetcher_field.recorded_sum(mod)
                    if ok {
                        m.sum = sum
                    }
                }
            }
            if mode & LIST_RETRACTED != 0 {
                add_retraction(ld, ctx, m)
            }
        }
    }
    if rs == nil {
        complete_from_mod_cache(info)
        return info
    }
    let r = replacement(ld, m)
    if r.path == "" {
        if cfg::build_mod == "vendor" {
        } else {
            complete_from_mod_cache(info)
        }
        return info
    }
    info.replace = &modinfo::ModulePublic { path: r.path, version: r.version }
    {
        let (v, ok) = raw_go_version.load(m)
        if ok {
            info.replace.go_version = assert_as<string>(v)
        }
    }
    if r.version == "" {
        if filepath::is_abs(r.path) {
            info.replace.dir = r.path
        } else {
            info.replace.dir = filepath::join(replace_relative_to(ld), r.path)
        }
        info.replace.go_mod = filepath::join(info.replace.dir, "go.mod")
    }
    if cfg::build_mod != "vendor" {
        complete_from_mod_cache(info.replace)
        info.dir = info.replace.dir
        info.go_mod = info.replace.go_mod
        info.retracted = info.replace.retracted
    }
    info.go_version = info.replace.go_version
    return info
}

// find_module searches for the module that contains the package at path.
// If the package was loaded, its containing module and true are returned.
// Otherwise, module.Version{} and false are returned.
function find_module(mutable pld: &PackageLoader, path: string) -> (module_val::Version, boolean) {
    {
        let (pkg, ok) = pld.pkg_cache.get(path)
        if ok {
            return (pkg.mod, pkg.mod != module_val::Version {})
        }
    }
    return (module_val::Version {}, false)
}

export function mod_info_prog(info: string, isgccgo: boolean) -> [byte] {
    if isgccgo {
        return fmt::appendf(nil, "package main\nimport _ \"unsafe\"\n//go:linkname __set_debug_modinfo__ runtime.setmodinfo\nfunc __set_debug_modinfo__(string)\nfunc init() { __set_debug_modinfo__(%q) }\n", mod_info_data(info))
    }
    return nil
}

export function mod_info_data(info: string) -> [byte] {
    return ((info_start as string) + info + (info_end as string)) as [byte]
}
