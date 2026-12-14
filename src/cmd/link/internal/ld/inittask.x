// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/link/internal/ld/inittask.go
module ld

import cmd.internal.objabi
import cmd.link.internal.loader
import cmd.link.internal.sym
import fmt
import sort

// Inittasks finds inittask records, figures out a good
// order to execute them in, and emits that order for the
// runtime to use.
// An inittask represents the initialization code that needs
// to be run for a package. For package p, the p..inittask
// symbol contains a list of init functions to run, both
// explicit user init functions and implicit compiler-generated
// init functions for initializing global variables like maps.
// In addition, inittask records have dependencies between each
// other, mirroring the import dependencies. So if package p
// imports package q, then there will be a dependency p -> q.
// We can't initialize package p until after package q has
// already been initialized.
// Package dependencies are encoded with relocations. If package
// p imports package q, then package p's inittask record will
// have a R_INITORDER relocation pointing to package q's inittask
// record. See cmd/compile/internal/pkginit/init.go.
// This function computes an ordering of all of the inittask
// records so that the order respects all the dependencies,
// and given that restriction, orders the inittasks in
// lexicographic order.
function (mutable ctxt: &Link).inittasks() {
    when ctxt.target.build_mode is {
        BUILD_MODE_EXE | BUILD_MODE_PIE | BUILD_MODE_C_ARCHIVE | BUILD_MODE_C_SHARED => {
            ctxt.arch_syms.main_inittasks = ctxt.inittask_sym(["main..inittask"], "go:main.inittasks")
        }
        BUILD_MODE_PLUGIN => {
            ctxt.arch_syms.main_inittasks = ctxt.inittask_sym([fmt::sprintf("%s..inittask", objabi::path_to_prefix(*flag_plugin_path))], "go:plugin.inittasks")
            ctxt.loader.set_attr_local(ctxt.arch_syms.main_inittasks, true)
        }
        BUILD_MODE_SHARED => {
            let mutable roots: [string] = nil
            for lib in ctxt.library {
                roots = roots.appending(fmt::sprintf("%s..inittask", objabi::path_to_prefix(lib.pkg)))
            }
            ctxt.arch_syms.main_inittasks = ctxt.inittask_sym(roots, "go:shlib.inittasks")
            ctxt.loader.set_attr_local(ctxt.arch_syms.main_inittasks, true)
        }
        _ => {
            exitf("unhandled build mode %d", ctxt.target.build_mode)
        }
    }
    let mutable ldr = ctxt.loader
    if ldr.lookup("runtime.runtime_inittasks", 0) != 0 {
        let t = ctxt.inittask_sym(["runtime..inittask"], "go:runtime.inittasks")
        let sh = ldr.lookup("runtime.runtime_inittasks", 0)
        let mutable sb = ldr.make_symbol_updater(sh)
        sb.set_size(0)
        sb.set_type(sym::SNOPTRDATA)
        sb.add_addr(ctxt.target.arch, t)
        sb.add_uint(ctxt.target.arch, (ldr.sym_size(t) / (ctxt.target.arch.ptr_size as int64)) as uint64)
        sb.add_uint(ctxt.target.arch, (ldr.sym_size(t) / (ctxt.target.arch.ptr_size as int64)) as uint64)
    }
}

// Link.inittask_sym builds a symbol containing pointers to all the inittasks
// that need to be run, given a list of root inittask symbols.
function (ctxt: &Link).inittask_sym(root_names: [string], sym_name: string) -> loader::Sym {
    let mutable ldr = ctxt.loader
    let mutable roots: [loader::Sym] = nil
    for n in root_names {
        let p = ldr.lookup(n, 0)
        if p != 0 {
            roots = roots.appending(p)
        }
    }
    if roots.length() == 0 {
        return 0
    }
    // Edges record dependencies between packages.
    // {from,to} is in edges if from's package imports to's package.
    // This list is used to implement reverse edge lookups.
    struct Edge {
        from: loader::Sym,
        to: loader::Sym,
    }
    let mutable edges: [Edge] = nil
    let mutable h: LexHeap = nil
    let mutable m = ({loader::Sym: integer})::new()
    let mutable q: [loader::Sym] = nil
    for p in roots {
        m[p] = 0
        q = q.appending(p)
    }
    while q.length() > 0 {
        let x = q[q.length() - 1]
        q = q[..<q.length() - 1]
        let mutable relocs = ldr.relocs(x)
        let n = relocs.count()
        let mutable ndeps = 0
        {
            let mutable i = 0
            while i < n {
                let r = relocs.at(i)
                if r.type() != objabi::R_INITORDER {
                    i += 1
                    continue
                }
                ndeps += 1
                let s = r.sym()
                edges = edges.appending(Edge { from: x, to: s })
                {
                    let (_, ok) = m[s]
                    if ok {
                        i += 1
                        continue
                    }
                }
                q = q.appending(s)
                m[s] = 0
                i += 1
            }
        }
        m[x] = ndeps
        if ndeps == 0 {
            h.push(ldr, x)
        }
    }
    sort::slice(edges, function(i: integer, j: integer) -> boolean {
        return edges[i].to < edges[j].to
    })
    let mutable sched = ldr.make_symbol_builder(sym_name)
    sched.set_type(sym::SNOPTRDATA)
    while not h.empty() {
        let s = h.pop(ldr)
        if ldr.sym_size(s) > 8 {
            sched.add_addr(ctxt.target.arch, s)
        }
        let a = sort::search(edges.length(), function(i: integer) -> boolean {
            return edges[i].to >= s
        })
        let b = sort::search(edges.length(), function(i: integer) -> boolean {
            return edges[i].to > s
        })
        for e in edges[a..<b] {
            m[e.from] -= 1
            if m[e.from] == 0 {
                h.push(ldr, e.from)
            }
        }
    }
    for (s, n) in m {
        if n != 0 {
            exitf("inittask for %s is not schedulable %d", ldr.sym_name(s), n)
        }
    }
    return sched.sym()
}
