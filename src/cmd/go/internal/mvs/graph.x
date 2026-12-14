// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/internal/mvs/graph.go
module mvs

import fmt
import slices
import cmd.go.internal.gover
import "golang.org/x/mod/module" as module_val

// Graph implements an incremental version of the MVS algorithm, with the
// requirements pushed by the caller instead of pulled by the MVS traversal.
export struct Graph {
    cmp: (string, string, string) -> integer,
    roots: [module_val::Version],
    required: {module_val::Version: [module_val::Version]},
    is_root: {module_val::Version: boolean},
    selected_field: {string: string},
}

// new_graph returns an incremental MVS graph containing only a set of root
// dependencies and using the given max function for version strings.
// The caller must ensure that the root slice is not modified while the Graph
// may be in use.
export function new_graph(cmp: (string, string, string) -> integer, roots: [module_val::Version]) -> &Graph {
    let mutable g = &Graph {
        cmp: cmp,
        roots: slices::clip(roots),
        required: ({module_val::Version: [module_val::Version]})::new(),
        is_root: ({module_val::Version: boolean})::new(),
        selected_field: ({string: string})::new(),
    }
    for m in roots {
        g.is_root[m] = true
        if g.cmp(m.path, g.selected(m.path), m.version) < 0 {
            g.selected_field[m.path] = m.version
        }
    }
    return g
}

// Graph.require adds the information that module m requires all modules in reqs.
// The reqs slice must not be modified after it is passed to Require.
// m must be reachable by some existing chain of requirements from g's target,
// and Require must not have been called for it already.
// If any of the modules in reqs has the same path as g's target,
// the target must have higher precedence than the version in req.
export function (mutable g: &Graph).require(m: module_val::Version, mutable reqs: [module_val::Version]) {
    {
        let (_, reachable) = g.is_root[m]
        if not reachable {
            panic(fmt::sprintf("%v is not reachable from any root", m))
        }
    }
    reqs = slices::clip(reqs)
    {
        let (_, dup) = g.required[m]
        if dup {
            panic(fmt::sprintf("requirements of %v have already been set", m))
        }
    }
    g.required[m] = reqs
    for dep in reqs {
        {
            let (_, ok) = g.is_root[dep]
            if not ok {
                g.is_root[dep] = false
            }
        }
        if g.cmp(dep.path, g.selected(dep.path), dep.version) < 0 {
            g.selected_field[dep.path] = dep.version
        }
    }
}

// Graph.required_by returns the slice of requirements passed to Require for m, if any,
// with its capacity reduced to its length.
// If Require has not been called for m, RequiredBy(m) returns ok=false.
// The caller must not modify the returned slice, but may safely append to it
// and may rely on it not to be modified.
export function (g: &Graph).required_by(m: module_val::Version) -> ([module_val::Version], boolean) {
    let mutable reqs: [module_val::Version] = nil
    let mutable ok: boolean = false
    (reqs, ok) = g.required[m]
    return (reqs, ok)
}

// Graph.selected returns the selected version of the given module path.
// If no version is selected, Selected returns version "none".
export function (g: &Graph).selected(path: string) -> string {
    let (v, ok) = g.selected_field[path]
    if not ok {
        return "none"
    }
    return v
}

// Graph.build_list returns the selected versions of all modules present in the Graph,
// beginning with the selected versions of each module path in the roots of g.
// The order of the remaining elements in the list is deterministic
// but arbitrary.
export function (mutable g: &Graph).build_list() -> [module_val::Version] {
    let mutable seen_root = ({string: boolean})::with_capacity(g.roots.length())
    let mutable list: [module_val::Version] = nil
    for r in g.roots {
        if seen_root[r.path] {
            continue
        }
        {
            let v = g.selected(r.path)
            if v != "none" {
                list = list.appending(module_val::Version { path: r.path, version: v })
            }
        }
        seen_root[r.path] = true
    }
    let unique_roots = list
    for (path, version) in g.selected_field {
        if not seen_root[path] {
            list = list.appending(module_val::Version { path: path, version: version })
        }
    }
    gover::mod_sort(list[unique_roots.length()..])
    return list
}

// Graph.walk_breadth_first invokes f once, in breadth-first order, for each module
// version other than "none" that appears in the graph, regardless of whether
// that version is selected.
export function (mutable g: &Graph).walk_breadth_first(f: (module_val::Version) -> unit) {
    let mutable queue: [module_val::Version] = nil
    let mutable enqueued = ({module_val::Version: boolean})::new()
    for m in g.roots {
        if m.version != "none" {
            queue = queue.appending(m)
            enqueued[m] = true
        }
    }
    while queue.length() > 0 {
        let m = queue[0]
        queue = queue[1..]
        f(m)
        let (reqs, _) = g.required_by(m)
        for r in reqs {
            if not enqueued[r] and r.version != "none" {
                queue = queue.appending(r)
                enqueued[r] = true
            }
        }
    }
}

// Graph.find_path reports a shortest requirement path starting at one of the roots of
// the graph and ending at a module version m for which f(m) returns true, or
// nil if no such path exists.
export function (mutable g: &Graph).find_path(f: (module_val::Version) -> boolean) -> [module_val::Version] {
    let mutable first_requires = ({module_val::Version: module_val::Version})::new()
    let mutable queue = g.roots
    for m in g.roots {
        first_requires[m] = module_val::Version {}
    }
    while queue.length() > 0 {
        let mutable m = queue[0]
        queue = queue[1..]
        if f(m) {
            let mutable path: [module_val::Version] = [m]
            loop {
                m = first_requires[m]
                if m.path == "" {
                    break
                }
                path = path.appending(m)
            }
            let mutable i = 0
            let mutable j = path.length() - 1
            while i < j {
                (path[i], path[j]) = (path[j], path[i])
                i += 1
                j -= 1
            }
            return path
        }
        let (reqs, _) = g.required_by(m)
        for r in reqs {
            {
                let (_, seen) = first_requires[r]
                if not seen {
                    queue = queue.appending(r)
                    first_requires[r] = m
                }
            }
        }
    }
    return nil
}
