// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package mvs implements Minimal Version Selection.
// See https://research.swtch.com/vgo-mvs.

// X 0.0.2 — src/cmd/go/internal/mvs/mvs.x
module mvs

import fmt
import slices
import sort
import sync
import cmd.internal.par
import "golang.org/x/mod/module" as module_val

// A Reqs is the requirement graph on which Minimal Version Selection (MVS) operates.
// The version strings are opaque except for the special version "none"
// (see the documentation for module.Version). In particular, MVS does not
// assume that the version strings are semantic versions; instead, the Max method
// gives access to the comparison operation.
// It must be safe to call methods on a Reqs from multiple tasks simultaneously.
// Because a Reqs may read the underlying graph from the network on demand,
// the MVS algorithms parallelize the traversal to overlap network delays.
export interface Reqs {
    function required(m: module_val::Version) -> ([module_val::Version], Error)
    function max(p: string, v1: string, v2: string) -> string
}

// An UpgradeReqs is a Reqs that can also identify available upgrades.
export interface UpgradeReqs extends Reqs {
    function upgrade(m: module_val::Version) -> (module_val::Version, Error)
}

// A DowngradeReqs is a Reqs that can also identify available downgrades.
export interface DowngradeReqs extends Reqs {
    function previous(m: module_val::Version) -> (module_val::Version, Error)
}

// build_list returns the build list for the target module.
// target is the root vertex of a module requirement graph. For cmd/go, this is
// typically the main module, but note that this algorithm is not intended to
// be Go-specific: module paths and versions are treated as opaque values.
// reqs describes the module requirement graph and provides an opaque method
// for comparing versions.
// BuildList traverses the graph and returns a list containing the highest
// version for each visited module. The first element of the returned list is
// target itself; reqs.Max requires target.Version to compare higher than all
// other versions, so no other version can be selected. The remaining elements
// of the list are sorted by path.
// See https://research.swtch.com/vgo-mvs for details.
export function build_list(targets: [module_val::Version], reqs: Reqs) -> ([module_val::Version], Error) {
    return build_list_inner(targets, reqs, nil)
}

function build_list_inner(targets: [module_val::Version], reqs: Reqs, upgrade: (module_val::Version) -> (module_val::Version, Error)) -> ([module_val::Version], Error) {
    let cmp = function(p: string, v1: string, v2: string) -> integer {
        if reqs.max(p, v1, v2) != v1 {
            return -1
        }
        if reqs.max(p, v2, v1) != v2 {
            return 1
        }
        return 0
    }
    let mutable mu = sync::Mutex {}
    let mutable g = new_graph(cmp, targets)
    let mutable upgrades = ({module_val::Version: module_val::Version})::new()
    let mutable errs = ({module_val::Version: Error})::new()
    let mutable work = par::Work<module_val::Version> {}
    for target in targets {
        work.add(target)
    }
    work.do(10, function(m: module_val::Version) {
        let mutable required: [module_val::Version] = nil
        let mutable err: Error = nil
        if m.version != "none" {
            (required, err) = reqs.required(m)
        }
        let mutable u = m
        if upgrade != nil {
            let (upgrade_to, up_err) = upgrade(m)
            if up_err == nil {
                u = upgrade_to
            } else if err == nil {
                err = up_err
            }
        }
        mu.lock()
        if err != nil {
            errs[m] = err
        }
        if u != m {
            upgrades[m] = u
            required = ([module_val::Version]) { u }.extend(required)
        }
        g.require(m, required)
        mu.unlock()
        for r in required {
            work.add(r)
        }
    })
    if errs.length() > 0 {
        let err_path = g.find_path(function(m: module_val::Version) -> boolean {
            return errs[m] != nil
        })
        if err_path.length() == 0 {
            panic("internal error: could not reconstruct path to module with error")
        }
        let err = errs[err_path[err_path.length() - 1]]
        let is_upgrade = function(from: module_val::Version, to: module_val::Version) -> boolean {
            {
                let (u, ok) = upgrades[from]
                if ok {
                    return u == to
                }
            }
            return false
        }
        return (nil, new_build_list_error(err, err_path, is_upgrade))
    }
    let list = g.build_list()
    {
        let vs = list[..<targets.length()]
        if not slices::equal(vs, targets) {
            panic(fmt::sprintf("mistake: chose versions %+v instead of targets %+v", vs, targets))
        }
    }
    return (list, nil)
}

// req returns the minimal requirement list for the target module,
// with the constraint that all module paths listed in base must
// appear in the returned list.
export function req(main_module: module_val::Version, base: [string], reqs: Reqs) -> ([module_val::Version], Error) {
    let (list, err) = build_list([main_module], reqs)
    if err != nil {
        return (nil, err)
    }
    let mutable max = ({string: string})::new()
    for m in list {
        max[m.path] = m.version
    }
    let mutable postorder: [module_val::Version] = nil
    let mutable req_cache = ({module_val::Version: [module_val::Version]})::new()
    req_cache[main_module] = nil
    let mutable walk: (module_val::Version) -> Error = nil
    walk = function(m: module_val::Version) -> Error {
        let (_, ok) = req_cache[m]
        if ok {
            return nil
        }
        let (required, err) = reqs.required(m)
        if err != nil {
            return err
        }
        req_cache[m] = required
        for m1 in required {
            {
                let err = walk(m1)
                if err != nil {
                    return err
                }
            }
        }
        postorder = postorder.appending(m)
        return nil
    }
    for m in list {
        {
            let err = walk(m)
            if err != nil {
                return (nil, err)
            }
        }
    }
    let mutable have = ({module_val::Version: boolean})::new()
    walk = function(m: module_val::Version) -> Error {
        if have[m] {
            return nil
        }
        have[m] = true
        for m1 in req_cache[m] {
            walk(m1)
        }
        return nil
    }
    let mutable min: [module_val::Version] = nil
    let mutable have_base = ({string: boolean})::new()
    for path in base {
        if have_base[path] {
            continue
        }
        let m = module_val::Version { path: path, version: max[path] }
        min = min.appending(m)
        walk(m)
        have_base[path] = true
    }
    {
        let mutable i = postorder.length() - 1
        while i >= 0 {
            let m = postorder[i]
            if max[m.path] != m.version {
                i -= 1
                continue
            }
            if not have[m] {
                min = min.appending(m)
                walk(m)
            }
            i -= 1
        }
    }
    sort::slice(min, function(i: integer, j: integer) -> boolean {
        return min[i].path < min[j].path
    })
    return (min, nil)
}

// upgrade_all returns a build list for the target module
// in which every module is upgraded to its latest version.
export function upgrade_all(target: module_val::Version, reqs: UpgradeReqs) -> ([module_val::Version], Error) {
    return build_list_inner([target], reqs, function(m: module_val::Version) -> (module_val::Version, Error) {
        if m.path == target.path {
            return (target, nil)
        }
        return reqs.upgrade(m)
    })
}

// upgrade returns a build list for the target module
// in which the given additional modules are upgraded.
export function upgrade(target: module_val::Version, reqs: UpgradeReqs, upgrade: [module_val::Version]...) -> ([module_val::Version], Error) {
    let (mutable list, err) = reqs.required(target)
    if err != nil {
        return (nil, err)
    }
    let mutable path_in_list = ({string: boolean})::with_capacity(list.length())
    for m in list {
        path_in_list[m.path] = true
    }
    list = (nil as [module_val::Version]).extend(list)
    let mutable upgrade_to = ({string: string})::with_capacity(upgrade.length())
    for u in upgrade {
        if not path_in_list[u.path] {
            list = list.appending(module_val::Version { path: u.path, version: "none" })
        }
        {
            let (prev, dup) = upgrade_to[u.path]
            if dup {
                upgrade_to[u.path] = reqs.max(u.path, prev, u.version)
            } else {
                upgrade_to[u.path] = u.version
            }
        }
    }
    return build_list_inner([target], &Override { target: target, list: list, reqs: reqs }, function(m: module_val::Version) -> (module_val::Version, Error) {
        {
            let (v, ok) = upgrade_to[m.path]
            if ok {
                return (module_val::Version { path: m.path, version: v }, nil)
            }
        }
        return (m, nil)
    })
}

// downgrade returns a build list for the target module
// in which the given additional modules are downgraded,
// potentially overriding the requirements of the target.
// The versions to be downgraded may be unreachable from reqs.Latest and
// reqs.Previous, but the methods of reqs must otherwise handle such versions
// correctly.
export function downgrade(target: module_val::Version, reqs: DowngradeReqs, downgrade: [module_val::Version]...) -> ([module_val::Version], Error) {
    let (mutable list, mutable err) = build_list([target], reqs)
    if err != nil {
        return (nil, err)
    }
    list = list[1..]
    let mutable max = ({string: string})::new()
    for r in list {
        max[r.path] = r.version
    }
    for d in downgrade {
        {
            let (v, ok) = max[d.path]
            if not ok or reqs.max(d.path, v, d.version) != d.version {
                max[d.path] = d.version
            }
        }
    }
    let mutable added = ({module_val::Version: boolean})::new()
    let mutable rdeps = ({module_val::Version: [module_val::Version]})::new()
    let mutable excluded = ({module_val::Version: boolean})::new()
    let mutable exclude: (module_val::Version) -> unit = nil
    exclude = function(m: module_val::Version) {
        if excluded[m] {
            return
        }
        excluded[m] = true
        for p in rdeps[m] {
            exclude(p)
        }
    }
    let mutable add: (module_val::Version) -> unit = nil
    add = function(m: module_val::Version) {
        if added[m] {
            return
        }
        added[m] = true
        {
            let (v, ok) = max[m.path]
            if ok and reqs.max(m.path, m.version, v) != v {
                exclude(m)
                return
            }
        }
        let (list, err) = reqs.required(m)
        if err != nil {
            exclude(m)
            return
        }
        for r in list {
            add(r)
            if excluded[r] {
                exclude(m)
                return
            }
            rdeps[r] = rdeps[r].appending(m)
        }
    }
    let mutable downgraded = ([module_val::Version])::with_capacity(list.length() + 1)
    downgraded = downgraded.appending(target)
    label 'list:
    for r in list {
        add(r)
        while excluded[r] {
            let (mutable p, err) = reqs.previous(r)
            if err != nil {
                return (nil, err)
            }
            {
                let v = max[r.path]
                if reqs.max(r.path, v, r.version) != v and reqs.max(r.path, p.version, v) != p.version {
                    p.version = v
                }
            }
            if p.version == "none" {
                continue 'list
            }
            add(p)
            r = p
        }
        downgraded = downgraded.appending(r)
    }
    let mutable actual: [module_val::Version] = nil
    (actual, err) = build_list([target], &Override { target: target, list: downgraded, reqs: reqs })
    if err != nil {
        return (nil, err)
    }
    let mutable actual_version = ({string: string})::with_capacity(actual.length())
    for m in actual {
        actual_version[m.path] = m.version
    }
    downgraded = downgraded[..<0]
    for m in list {
        {
            let (v, ok) = actual_version[m.path]
            if ok {
                downgraded = downgraded.appending(module_val::Version { path: m.path, version: v })
            }
        }
    }
    return build_list([target], &Override { target: target, list: downgraded, reqs: reqs })
}

struct Override {
    target: module_val::Version,
    list: [module_val::Version],
    export reqs: Reqs,
}

export function (self_recv: Override).max(p: string, v1: string, v2: string) -> string {
    return self_recv.reqs.max(p, v1, v2)
}

export function (r: &Override).required(m: module_val::Version) -> ([module_val::Version], Error) {
    if m == r.target {
        return (r.list, nil)
    }
    return r.reqs.required(m)
}
