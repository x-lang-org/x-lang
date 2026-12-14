// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/internal/modload/mvs.go
module modload

import context
import errors
import os
import sort
import cmd.go.internal.gover
import cmd.go.internal.modfetch
import cmd.go.internal.modfetch.codehost
import "golang.org/x/mod/module" as module_val

// cmp_version implements the comparison for versions in the module loader.
// It is consistent with gover.ModCompare except that as a special case,
// the version "" is considered higher than all other versions.
// The main module (also known as the target) has no version and must be chosen
// over other versions of the same module in the module dependency graph.
function cmp_version(p: string, v1: string, v2: string) -> integer {
    if v2 == "" {
        if v1 == "" {
            return 0
        }
        return -1
    }
    if v1 == "" {
        return 1
    }
    return gover::mod_compare(p, v1, v2)
}

// MvsReqs implements mvs.Reqs for module semantic versions,
// with any exclusions or replacements applied internally.
struct MvsReqs {
    ld: &Loader,
    roots: [module_val::Version],
}

export function (mutable r: &MvsReqs).required(mod: module_val::Version) -> ([module_val::Version], Error) {
    if mod.version == "" and r.ld.main_modules.contains(mod.path) {
        return (r.roots, nil)
    }
    if mod.version == "none" {
        return (nil, nil)
    }
    let (summary, err) = go_mod_summary(r.ld, mod)
    if err != nil {
        return (nil, err)
    }
    return (summary.require, nil)
}

// MvsReqs.max returns the maximum of v1 and v2 according to gover.ModCompare.
// As a special case, the version "" is considered higher than all other
// versions. The main module (also known as the target) has no version and must
// be chosen over other versions of the same module in the module dependency
// graph.
export function (&MvsReqs).max(p: string, v1: string, v2: string) -> string {
    if cmp_version(p, v1, v2) < 0 {
        return v2
    }
    return v1
}

// MvsReqs.upgrade is a no-op, here to implement mvs.Reqs.
// The upgrade logic for go get -u is in ../modget/get.go.
export function (&MvsReqs).upgrade(m: module_val::Version) -> (module_val::Version, Error) {
    return (m, nil)
}

function versions(ld: &Loader, ctx: context::Context, path: string, allowed: AllowedFunc) -> ([string], &codehost::Origin, Error) {
    let mutable versions: [string] = nil
    let mutable origin: &codehost::Origin = nil
    let mutable err: Error = nil
    err = modfetch::try_proxies(function(proxy: string) -> Error {
        let (repo, mutable err) = lookup_repo(ld, ctx, proxy, path)
        if err != nil {
            return err
        }
        let mutable all_versions: &modfetch::Versions = nil
        (all_versions, err) = repo.versions(ctx, "")
        if err != nil {
            return err
        }
        let mutable allowed_versions = ([string])::with_capacity(all_versions.list.length())
        for v in all_versions.list {
            {
                let err = allowed(ctx, module_val::Version { path: path, version: v })
                if err == nil {
                    allowed_versions = allowed_versions.appending(v)
                } else if not errors::is(err, err_disallowed) {
                    return err
                }
            }
        }
        versions = allowed_versions
        origin = all_versions.origin
        return nil
    })
    return (versions, origin, err)
}

// previous_version returns the tagged version of m.Path immediately prior to
// m.Version, or version "none" if no prior version is tagged.
// Since the version of a main module is not found in the version list,
// it has no previous version.
function previous_version(mutable ld: &Loader, ctx: context::Context, m: module_val::Version) -> (module_val::Version, Error) {
    if m.version == "" and ld.main_modules.contains(m.path) {
        return (module_val::Version { path: m.path, version: "none" }, nil)
    }
    let (list, _, err) = versions(ld, ctx, m.path, ld.check_allowed)
    if err != nil {
        if errors::is(err, os::err_not_exist) {
            return (module_val::Version { path: m.path, version: "none" }, nil)
        }
        return (module_val::Version {}, err)
    }
    let i = sort::search(list.length(), function(i: integer) -> boolean {
        return gover::mod_compare(m.path, list[i], m.version) >= 0
    })
    if i > 0 {
        return (module_val::Version { path: m.path, version: list[i - 1] }, nil)
    }
    return (module_val::Version { path: m.path, version: "none" }, nil)
}

export function (r: &MvsReqs).previous(m: module_val::Version) -> (module_val::Version, Error) {
    return previous_version(r.ld, context::todo(), m)
}
